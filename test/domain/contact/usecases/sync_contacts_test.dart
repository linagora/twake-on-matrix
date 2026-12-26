import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/contact/policy/contact_resolution_policy.dart';
import 'package:twake_chat/domain/contact/repositories/unified_contact_repository.dart';
import 'package:twake_chat/domain/contact/sources/contact_source.dart';
import 'package:twake_chat/domain/contact/usecases/sync_contacts.dart';

import '../fakes/fake_unified_contact_repository.dart';

class _FakeSource implements ContactSource {
  _FakeSource(this.kind, this._contacts, {this.throws = false});

  @override
  final ContactSourceKind kind;

  final List<SourcedContact> _contacts;
  final bool throws;

  @override
  Future<List<SourcedContact>> fetch(String userId) async {
    if (throws) throw Exception('source unavailable');
    return _contacts;
  }
}

/// Ends the session while it is being fetched: the account was switched.
class _EndsSessionSource implements ContactSource {
  _EndsSessionSource(this._endSession);

  final void Function() _endSession;

  @override
  ContactSourceKind get kind => ContactSourceKind.tomAddressBook;

  @override
  Future<List<SourcedContact>> fetch(String userId) async {
    _endSession();
    return const [
      SourcedContact(
        matrixId: '@late:server',
        value: ContactSourceValue(
          kind: ContactSourceKind.tomAddressBook,
          displayName: 'Late',
        ),
      ),
    ];
  }
}

/// Keeps what each [upsertAll] was given.
class _RecordingRepository extends Fake implements UnifiedContactRepository {
  _RecordingRepository(this._repository, this._writes);

  final UnifiedContactRepository _repository;
  final List<List<UnifiedContact>> _writes;

  @override
  Future<List<UnifiedContact>> getContacts(String userId) =>
      _repository.getContacts(userId);

  @override
  Future<void> upsertAll(String userId, Iterable<UnifiedContact> contacts) {
    _writes.add(contacts.toList());
    return _repository.upsertAll(userId, contacts);
  }
}

void main() {
  const userId = '@me:server';
  late FakeUnifiedContactRepository repository;

  setUp(() => repository = FakeUnifiedContactRepository());
  tearDown(() => repository.dispose());

  SyncContactsUseCase useCaseWith(List<ContactSource> sources) =>
      SyncContactsUseCase(
        repository: repository,
        policy: const ContactResolutionPolicy(),
        sources: sources,
      );

  ContactSource source(
    ContactSourceKind kind, [
    List<SourcedContact> contacts = const [],
  ]) => _FakeSource(kind, contacts);

  SourcedContact sourced(
    String matrixId,
    ContactSourceKind kind,
    String name,
  ) => SourcedContact(
    matrixId: matrixId,
    value: ContactSourceValue(kind: kind, displayName: name),
  );

  Future<void> storeContact(
    String matrixId,
    ContactSourceKind kind,
    String name,
  ) => repository.upsert(
    userId,
    UnifiedContact(
      matrixId: matrixId,
      canonicalDisplayName: name,
      sources: [ContactSourceValue(kind: kind, displayName: name)],
    ),
  );

  /// Syncs against an address book that returns nobody.
  Future<List<UnifiedContact>> syncWithEmptyAddressBook() =>
      useCaseWith([source(ContactSourceKind.tomAddressBook)]).execute(userId);

  /// Jean, known from the ToM address book and aliased by the phonebook.
  Future<void> storeJeanWithAlias() => repository.upsert(
    userId,
    const UnifiedContact(
      matrixId: '@jean:server',
      canonicalDisplayName: 'Jean Dupont',
      localAlias: 'Jean Travail',
      sources: [
        ContactSourceValue(
          kind: ContactSourceKind.tomAddressBook,
          displayName: 'Jean Dupont',
        ),
        ContactSourceValue(
          kind: ContactSourceKind.phonebook,
          displayName: 'Jean Travail',
        ),
      ],
    ),
  );

  test(
    'merges sources by matrixId and persists the resolved contacts',
    () async {
      const matrixId = '@jean:server';
      final useCase = SyncContactsUseCase(
        repository: repository,
        policy: const ContactResolutionPolicy(),
        sources: [
          _FakeSource(ContactSourceKind.tomAddressBook, const [
            SourcedContact(
              matrixId: matrixId,
              value: ContactSourceValue(
                kind: ContactSourceKind.tomAddressBook,
                displayName: 'Jean Dupont',
                emails: ['jean@company.com'],
              ),
            ),
          ]),
          _FakeSource(ContactSourceKind.phonebook, const [
            SourcedContact(
              matrixId: matrixId,
              value: ContactSourceValue(
                kind: ContactSourceKind.phonebook,
                displayName: 'Jean Travail',
                phones: ['+33123456789'],
              ),
            ),
          ]),
        ],
      );

      final contacts = await useCase.execute(userId);

      expect(contacts, hasLength(1));
      expect(contacts.single.canonicalDisplayName, 'Jean Dupont');
      expect(contacts.single.resolvedDisplayName, 'Jean Travail');
      expect(contacts.single.emails, ['jean@company.com']);
      expect(contacts.single.phones, ['+33123456789']);

      expect(repository.store[matrixId], contacts.single);
    },
  );

  test(
    'a failing source does not prevent the others from being merged',
    () async {
      final useCase = useCaseWith([
        _FakeSource(ContactSourceKind.tomAddressBook, const [], throws: true),
        source(ContactSourceKind.matrixProfile, [
          sourced('@a:server', ContactSourceKind.matrixProfile, 'A'),
        ]),
      ]);

      final contacts = await useCase.execute(userId);

      expect(contacts, hasLength(1));
      expect(contacts.single.matrixId, '@a:server');
    },
  );

  test('a blank address book entry before the same name is not a '
      'rename', () async {
    const bob = '@bob:server';
    const addressBook = ContactSourceKind.tomAddressBook;
    final userInfo = ContactSourceValue(
      kind: ContactSourceKind.tomUserInfo,
      displayName: 'Bob',
      updatedAt: DateTime.utc(2026),
    );
    await repository.upsert(
      userId,
      UnifiedContact(
        matrixId: bob,
        sources: [
          const ContactSourceValue(kind: addressBook, displayName: 'Bob'),
          userInfo,
        ],
      ),
    );

    await useCaseWith([
      source(addressBook, [
        sourced(bob, addressBook, ' '),
        sourced(bob, addressBook, 'Bob'),
      ]),
    ]).execute(userId);

    expect(repository.store[bob]?.sources, contains(userInfo));
  });

  test('writes only the contacts that changed', () async {
    final writes = <List<UnifiedContact>>[];
    Future<void> syncWith(List<SourcedContact> contacts) => SyncContactsUseCase(
      repository: _RecordingRepository(repository, writes),
      policy: const ContactResolutionPolicy(),
      sources: [source(ContactSourceKind.tomAddressBook, contacts)],
    ).execute(userId);
    const kind = ContactSourceKind.tomAddressBook;
    final jean = sourced('@jean:server', kind, 'Jean');

    await syncWith([jean, sourced('@eve:server', kind, 'Eve')]);
    await syncWith([jean, sourced('@eve:server', kind, 'Eve')]);
    await syncWith([jean, sourced('@eve:server', kind, 'Eve Martin')]);

    expect(
      [
        for (final contacts in writes)
          [for (final contact in contacts) contact.displayNameOrId],
      ],
      [
        ['Jean', 'Eve'],
        ['Eve Martin'],
      ],
    );
  });

  test('empty sources do not write to the repository', () async {
    await syncWithEmptyAddressBook();

    expect(repository.store, isEmpty);
  });

  test('drops stored values from a source that succeeded but no longer returns '
      'the contact', () async {
    const matrixId = '@jean:server';
    await storeJeanWithAlias();

    final useCase = useCaseWith([
      source(ContactSourceKind.tomAddressBook, [
        sourced(matrixId, ContactSourceKind.tomAddressBook, 'Jean Dupont'),
      ]),
      source(ContactSourceKind.phonebook),
    ]);

    final contacts = await useCase.execute(userId);

    expect(contacts, hasLength(1));
    expect(contacts.single.localAlias, isNull);
    expect(contacts.single.resolvedDisplayName, 'Jean Dupont');
    expect(repository.store[matrixId]!.sources.map((value) => value.kind), [
      ContactSourceKind.tomAddressBook,
    ]);
  });

  for (final kind in [
    ContactSourceKind.tomAddressBook,
    ContactSourceKind.tomUserInfo,
  ]) {
    test('deletes a contact that only ${kind.name} knew and no source returns '
        'anymore', () async {
      await storeContact('@jean:server', kind, 'Jean Dupont');

      final contacts = await syncWithEmptyAddressBook();

      expect(contacts, isEmpty);
      expect(repository.store, isEmpty);
    });
  }

  test('keeps the last known values of a source that failed', () async {
    const matrixId = '@jean:server';
    await storeJeanWithAlias();

    final useCase = useCaseWith([
      source(ContactSourceKind.tomAddressBook, [
        sourced(matrixId, ContactSourceKind.tomAddressBook, 'Jean Dupont'),
      ]),
      _FakeSource(ContactSourceKind.phonebook, const [], throws: true),
    ]);

    final contacts = await useCase.execute(userId);

    expect(contacts.single.localAlias, 'Jean Travail');
    expect(repository.store[matrixId]!.localAlias, 'Jean Travail');
  });

  test('preserves a manual-only contact that no source returns', () async {
    const matrixId = '@manual:server';
    await storeContact(matrixId, ContactSourceKind.manual, 'Manual Entry');

    final contacts = await syncWithEmptyAddressBook();

    expect(contacts, hasLength(1));
    expect(contacts.single.matrixId, matrixId);
    expect(repository.store.containsKey(matrixId), isTrue);
  });

  test(
    'retains the enrichment values of a contact the sources still return',
    () async {
      const matrixId = '@jean:server';
      await repository.upsert(
        userId,
        const UnifiedContact(
          matrixId: matrixId,
          canonicalDisplayName: 'Jean Dupont',
          sources: [
            ContactSourceValue(
              kind: ContactSourceKind.tomAddressBook,
              displayName: 'Jean Dupont',
            ),
            ContactSourceValue(
              kind: ContactSourceKind.tomUserInfo,
              displayName: 'Jean D. (LDAP)',
              avatarUrl: 'mxc://server/jean',
            ),
          ],
        ),
      );

      final useCase = useCaseWith([
        source(ContactSourceKind.tomAddressBook, [
          sourced(matrixId, ContactSourceKind.tomAddressBook, 'Jean Dupont'),
        ]),
      ]);

      final contacts = await useCase.execute(userId);

      expect(contacts.single.sources.map((value) => value.kind), [
        ContactSourceKind.tomAddressBook,
        ContactSourceKind.tomUserInfo,
      ]);
      expect(contacts.single.avatarUrl, 'mxc://server/jean');
    },
  );

  group('isCurrent guard', () {
    SyncContactsUseCase buildUseCase() => useCaseWith([
      source(ContactSourceKind.tomAddressBook, [
        sourced('@a:server', ContactSourceKind.tomAddressBook, 'Alice'),
      ]),
    ]);

    test('writes normally while the session is current', () async {
      await buildUseCase().execute(userId, isCurrent: () => true);

      expect(repository.store.keys, ['@a:server']);
    });

    test('drops the fetched contacts of a session that is over', () async {
      final contacts = await buildUseCase().execute(
        userId,
        isCurrent: () => false,
      );

      expect(contacts, isEmpty);
      expect(repository.store, isEmpty);
    });

    test('does not delete anything once the session is over', () async {
      await storeContact(
        '@ghost:server',
        ContactSourceKind.tomAddressBook,
        'Ghost',
      );

      await buildUseCase().execute(userId, isCurrent: () => false);

      expect(repository.store.keys, ['@ghost:server']);
    });

    test(
      'the session ending while the sources load drops the result',
      () async {
        var current = true;
        final useCase = useCaseWith([
          _EndsSessionSource(() => current = false),
        ]);

        await useCase.execute(userId, isCurrent: () => current);

        expect(repository.store, isEmpty);
      },
    );
  });
}
