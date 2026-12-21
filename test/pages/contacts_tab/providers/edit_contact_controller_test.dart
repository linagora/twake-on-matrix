import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/contact/phonebook/address_book_broadcaster.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/contact/exceptions/personal_contact_exception.dart';
import 'package:twake_chat/domain/contact/policy/contact_resolution_policy.dart';
import 'package:twake_chat/domain/contact/sources/contact_source.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/edit_contact_controller.dart';
import 'package:twake_chat/pages/contacts_tab/providers/personal_contact_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/pages/contacts_tab/states/edit_contact_state.dart';

import '../../../domain/contact/fakes/build_contact_sync_service.dart';
import '../../../domain/contact/fakes/fake_personal_contact_repository.dart';
import '../../../domain/contact/fakes/fake_unified_contact_repository.dart';

class _Broadcaster extends AddressBookBroadcaster {
  _Broadcaster() : super(_noClient);

  static Null _noClient() => null;

  int notifications = 0;
  bool fails = false;

  @override
  AddressBookBroadcaster pinnedToActiveAccount() => this;

  @override
  Future<void> notifyOtherDevices() async {
    notifications++;
    if (fails) throw Exception('to-device send failed');
  }
}

class _ServerAddressBook implements ContactSource {
  _ServerAddressBook(this._server);

  final FakePersonalContactRepository _server;

  @override
  ContactSourceKind get kind => ContactSourceKind.tomAddressBook;

  @override
  Future<List<SourcedContact>> fetch(String userId) async => [
    if (_server.contact case final contact?)
      SourcedContact(
        matrixId: contact.matrixId,
        value: ContactSourceValue(kind: kind, displayName: contact.displayName),
      ),
  ];
}

class _Account extends Fake implements Client {
  _Account(this.userID);

  @override
  final String userID;

  int notifications = 0;

  @override
  String get deviceID => 'DEVICE';

  @override
  String generateUniqueTransactionId() => 'txn';

  @override
  Future<void> sendToDevice(
    String eventType,
    String txnId,
    Map<String, Map<String, Map<String, dynamic>>> messages,
  ) async => notifications++;
}

enum _Outcome { renamed, unchanged, refused, broken }

class _UnreadableStore extends FakeUnifiedContactRepository {
  @override
  Future<UnifiedContact?> getByMatrixId(String userId, String matrixId) =>
      Future.error(Exception('store unreadable'));
}

void main() {
  const userId = '@me:server';
  const bob = '@bob:server';
  late FakePersonalContactRepository repository;
  late FakeUnifiedContactRepository store;
  late _Broadcaster broadcaster;

  setUp(() async {
    repository = FakePersonalContactRepository(bobContact);
    store = FakeUnifiedContactRepository();
    broadcaster = _Broadcaster();
    await store.upsert(
      userId,
      const ContactResolutionPolicy().resolve(
        matrixId: bob,
        values: const [
          ContactSourceValue(
            kind: ContactSourceKind.tomAddressBook,
            displayName: 'Bob Old',
          ),
        ],
      ),
    );
  });

  tearDown(() async {
    await Future<void>.delayed(Duration.zero);
    store.dispose();
  });

  ProviderContainer containerWith({
    String? currentUserId = userId,
    FakeUnifiedContactRepository? contactStore,
    bool listened = true,
  }) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUserIdProvider.overrideWithValue(currentUserId),
        unifiedContactProvider(bob).overrideWithValue(null),
        personalContactRepositoryProvider.overrideWithValue(repository),
        addressBookBroadcasterProvider.overrideWithValue(broadcaster),
        contactSyncServiceProvider(userId).overrideWithValue(
          buildContactSyncService(
            userId: userId,
            repository: contactStore ?? store,
            sources: [_ServerAddressBook(repository)],
          ),
        ),
      ],
    );
    if (listened) {
      container.listen(editContactControllerProvider(bob), (_, _) {});
    }
    return container;
  }

  EditContactController controllerOf(ProviderContainer container) =>
      container.read(editContactControllerProvider(bob).notifier);

  EditContactState stateOf(ProviderContainer container) =>
      container.read(editContactControllerProvider(bob));

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  final failedWithRenameError = isA<EditContactFailed>().having(
    (state) => state.error,
    'error',
    isA<ContactRenameException>(),
  );

  test(
    'saves the name, renames the store entry and notifies devices',
    () async {
      final container = containerWith();
      container.listen(personalContactProvider(bob), (_, _) {});
      await container.read(personalContactProvider(bob).future);

      final saved = await controllerOf(container).save(bobContact, ' Robert ');
      await settle();

      expect(saved, isTrue);
      expect(stateOf(container), const EditContactState.editing());
      expect(repository.renames, ['Robert']);
      expect(broadcaster.notifications, 1);
      expect(store.store[bob]?.resolvedDisplayName, 'Robert');
      final refetched = await container.read(
        personalContactProvider(bob).future,
      );
      expect(refetched?.displayName, 'Robert');
    },
  );

  test('an unchanged name succeeds without a write', () async {
    final container = containerWith();

    final saved = await controllerOf(container).save(bobContact, 'Bob Old');

    expect(saved, isTrue);
    expect(stateOf(container), const EditContactState.editing());
    expect(repository.renames, isEmpty);
    expect(broadcaster.notifications, 0);
  });

  test('a rename failure ends in the failed state', () async {
    repository.fails = true;
    final container = containerWith();

    final saved = await controllerOf(container).save(bobContact, 'Robert');

    expect(saved, isFalse);
    expect(stateOf(container), failedWithRenameError);
    expect(broadcaster.notifications, 0);
  });

  test(
    'an unexpected error leaves the saving state and reaches the caller',
    () async {
      repository.unexpectedRenameError = StateError('broken');
      final container = containerWith();

      await expectLater(
        controllerOf(container).save(bobContact, 'Robert'),
        throwsA(isA<StateError>()),
      );

      expect(stateOf(container), const EditContactState.editing());
    },
  );

  test('a second save while saving is refused', () async {
    repository.gate = Completer<void>();
    final container = containerWith();

    final first = controllerOf(container).save(bobContact, 'Robert');
    final second = await controllerOf(container).save(bobContact, 'Rob');
    repository.gate!.complete();

    expect(second, isFalse);
    expect(await first, isTrue);
    expect(repository.renames, ['Robert']);
  });

  test('an unwatched save keeps its controller until it ends', () async {
    repository.gate = Completer<void>();
    final container = containerWith(listened: false);

    final first = controllerOf(container).save(bobContact, 'Robert');
    await settle();
    final second = controllerOf(container).save(bobContact, 'Rob');
    repository.gate!.complete();

    expect(await second, isFalse);
    expect(await first, isTrue);
    expect(repository.renames, ['Robert']);
  });

  test('without an account the name is saved and devices notified', () async {
    final container = containerWith(currentUserId: null);

    final saved = await controllerOf(container).save(bobContact, 'Robert');
    await settle();

    expect(saved, isTrue);
    expect(broadcaster.notifications, 1);
    expect(store.store[bob]?.resolvedDisplayName, 'Bob Old');
  });

  test('a failed store update or device notification keeps the save', () async {
    broadcaster.fails = true;
    final unreadable = _UnreadableStore();
    addTearDown(unreadable.dispose);
    final container = containerWith(contactStore: unreadable);

    final saved = await controllerOf(container).save(bobContact, 'Robert');
    await settle();

    expect(saved, isTrue);
    expect(stateOf(container), const EditContactState.editing());
    expect(broadcaster.notifications, 1);
  });

  void arrange(_Outcome outcome) {
    repository.fails = outcome == _Outcome.refused;
    repository.unexpectedRenameError = outcome == _Outcome.broken
        ? StateError('broken')
        : null;
  }

  Future<void> saveExpecting(ProviderContainer container, _Outcome outcome) {
    final save = controllerOf(
      container,
    ).save(bobContact, outcome == _Outcome.unchanged ? 'Bob Old' : 'Robert');
    return switch (outcome) {
      _Outcome.broken => expectLater(save, throwsStateError),
      _Outcome.refused => expectLater(save, completion(isFalse)),
      _ => expectLater(save, completion(isTrue)),
    };
  }

  Matcher endStateAfter(_Outcome outcome) => switch (outcome) {
    _Outcome.renamed ||
    _Outcome.unchanged ||
    _Outcome.broken => equals(const EditContactState.editing()),
    _Outcome.refused => failedWithRenameError,
  };

  for (final outcome in _Outcome.values) {
    test('from editing, a ${outcome.name} save ends in its state', () async {
      final container = containerWith();
      arrange(outcome);

      await saveExpecting(container, outcome);

      expect(stateOf(container), endStateAfter(outcome));
    });

    test('from failed, a ${outcome.name} save ends in its state', () async {
      final container = containerWith();
      arrange(_Outcome.refused);
      await saveExpecting(container, _Outcome.refused);
      expect(stateOf(container), failedWithRenameError);
      arrange(outcome);

      await saveExpecting(container, outcome);

      expect(stateOf(container), endStateAfter(outcome));
    });

    test(
      'from saving, a ${outcome.name} save is refused, the held one ends',
      () async {
        final container = containerWith();
        final states = <EditContactState>[];
        container.listen(
          editContactControllerProvider(bob),
          (_, next) => states.add(next),
        );
        repository.gate = Completer<void>();
        arrange(outcome);
        final held = saveExpecting(
          container,
          outcome == _Outcome.unchanged ? _Outcome.renamed : outcome,
        );
        expect(stateOf(container), const EditContactState.saving());

        final refused = await controllerOf(
          container,
        ).save(bobContact, outcome == _Outcome.unchanged ? 'Bob Old' : 'Rob');
        expect(refused, isFalse);
        expect(stateOf(container), const EditContactState.saving());
        expect(repository.renames, ['Robert']);
        repository.gate!.complete();
        await held;

        expect(stateOf(container), endStateAfter(outcome));
        expect(states.last, isNot(const EditContactState.saving()));
      },
    );
  }

  test('a retry from failed saves the name', () async {
    final container = containerWith();
    arrange(_Outcome.refused);
    await saveExpecting(container, _Outcome.refused);
    arrange(_Outcome.renamed);

    final saved = await controllerOf(container).save(bobContact, 'Robert');

    expect(saved, isTrue);
    expect(stateOf(container), const EditContactState.editing());
    expect(repository.renames, ['Robert', 'Robert']);
    expect(repository.contact?.displayName, 'Robert');
  });

  test(
    'a switch during the save renames and notifies the account that saved',
    () async {
      const otherUserId = '@other:server';
      final saving = _Account(userId);
      final switchedTo = _Account(otherUserId);
      Client? activeClient = saving;
      String? activeUserId = userId;
      final otherStore = FakeUnifiedContactRepository();
      addTearDown(otherStore.dispose);
      repository.gate = Completer<void>();
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWith((ref) => activeUserId),
          unifiedContactProvider(bob).overrideWithValue(null),
          personalContactRepositoryProvider.overrideWithValue(repository),
          addressBookBroadcasterProvider.overrideWithValue(
            AddressBookBroadcaster(() => activeClient),
          ),
          contactSyncServiceProvider(userId).overrideWithValue(
            buildContactSyncService(
              userId: userId,
              repository: store,
              sources: [_ServerAddressBook(repository)],
            ),
          ),
          contactSyncServiceProvider(otherUserId).overrideWithValue(
            buildContactSyncService(
              userId: otherUserId,
              repository: otherStore,
            ),
          ),
        ],
      );
      container.listen(editContactControllerProvider(bob), (_, _) {});

      final save = controllerOf(container).save(bobContact, 'Robert');
      activeClient = switchedTo;
      activeUserId = otherUserId;
      container.invalidate(currentUserIdProvider);
      repository.gate!.complete();
      await save;
      await settle();

      expect(saving.notifications, 1);
      expect(switchedTo.notifications, 0);
      expect(store.store[bob]?.resolvedDisplayName, 'Robert');
      expect(otherStore.store, isEmpty);
    },
  );
}
