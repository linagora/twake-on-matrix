import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/policy/contact_resolution_policy.dart';
import 'package:twake_chat/domain/contact/sources/contact_source.dart';

import '../fakes/build_contact_sync_service.dart';
import '../fakes/fake_unified_contact_repository.dart';

class _AddressBook implements ContactSource {
  String name = 'Bob Old';
  Completer<void>? gate;

  @override
  ContactSourceKind get kind => ContactSourceKind.tomAddressBook;

  @override
  Future<List<SourcedContact>> fetch(String userId) async {
    final fetchedName = name;
    await gate?.future;
    return [
      SourcedContact(
        matrixId: '@bob:server',
        value: ContactSourceValue(kind: kind, displayName: fetchedName),
      ),
    ];
  }
}

void main() {
  const userId = '@me:server';
  const bob = '@bob:server';
  late FakeUnifiedContactRepository repository;
  late _AddressBook addressBook;

  setUp(() async {
    repository = FakeUnifiedContactRepository();
    addressBook = _AddressBook();
    await repository.upsert(
      userId,
      const ContactResolutionPolicy().resolve(
        matrixId: bob,
        values: const [
          ContactSourceValue(
            kind: ContactSourceKind.tomAddressBook,
            displayName: 'Bob Old',
          ),
          ContactSourceValue(
            kind: ContactSourceKind.tomUserInfo,
            displayName: 'Bob Old',
          ),
        ],
      ),
    );
  });

  tearDown(() => repository.dispose());

  test('a rename shows at once over the cached user info', () async {
    final service = buildContactSyncService(
      userId: userId,
      repository: repository,
    );

    await service.renameContact(bob, 'Robert');

    expect(repository.store[bob]?.resolvedDisplayName, 'Robert');
  });

  test(
    'a rename made on another device shows over the stored user info',
    () async {
      final service = buildContactSyncService(
        userId: userId,
        repository: repository,
        sources: [addressBook],
      );
      addressBook.name = 'Robert';

      await service.refresh();

      expect(repository.store[bob]?.resolvedDisplayName, 'Robert');
    },
  );

  test('an unchanged address book keeps the cached user info', () async {
    final service = buildContactSyncService(
      userId: userId,
      repository: repository,
      sources: [addressBook],
    );

    await service.refresh();

    expect(
      repository.store[bob]?.sources.map((source) => source.kind),
      contains(ContactSourceKind.tomUserInfo),
    );
  });

  test(
    'a rename of a contact the store does not hold writes nothing',
    () async {
      final service = buildContactSyncService(
        userId: userId,
        repository: repository,
      );

      await service.renameContact('@carol:server', 'Carol');

      expect(repository.store.keys, [bob]);
    },
  );

  test('a rename waits for the refresh in progress and wins over it', () async {
    addressBook.gate = Completer<void>();
    final service = buildContactSyncService(
      userId: userId,
      repository: repository,
      sources: [addressBook],
    );

    final refresh = service.refresh();
    await pumpEventQueue();
    final rename = service.renameContact(bob, 'Robert');
    await pumpEventQueue();

    expect(repository.store[bob]?.resolvedDisplayName, 'Bob Old');

    addressBook.gate!.complete();
    await Future.wait([refresh, rename]);

    expect(repository.store[bob]?.resolvedDisplayName, 'Robert');
  });

  test('a rename queued after clear writes nothing', () async {
    addressBook.gate = Completer<void>();
    final service = buildContactSyncService(
      userId: userId,
      repository: repository,
      sources: [addressBook],
    );

    final refresh = service.refresh();
    await pumpEventQueue();
    final clear = service.clear();
    final rename = service.renameContact(bob, 'Robert');
    addressBook.gate!.complete();
    await Future.wait([refresh, clear, rename]);

    expect(repository.store, isEmpty);
  });
}
