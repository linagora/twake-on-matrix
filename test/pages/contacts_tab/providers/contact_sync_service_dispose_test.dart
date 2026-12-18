import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/contact/sources/tom_user_info_source.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/sources/contact_source.dart';
import 'package:twake_chat/domain/contact/sources/phonebook_resolver.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';

import '../../../domain/contact/fakes/fake_unified_contact_repository.dart';

const _userId = '@me:server';

/// A source still answering when the account's contacts are torn down.
class _SlowSource implements ContactSource {
  final answer = Completer<List<SourcedContact>>();

  @override
  ContactSourceKind get kind => ContactSourceKind.matrixRoomMember;

  @override
  Future<List<SourcedContact>> fetch(String userId) => answer.future;
}

class _NoEnricher extends Fake implements TomUserInfoSource {}

class _NoPhonebook extends Fake implements PhonebookResolver {}

void main() {
  test('a refresh still running when the contacts of its account are '
      'disposed ends quietly and stores nothing', () async {
    final repository = FakeUnifiedContactRepository();
    addTearDown(repository.dispose);
    final source = _SlowSource();
    final container = ProviderContainer(
      overrides: [
        currentUserIdProvider.overrideWithValue(_userId),
        unifiedContactRepositoryProvider.overrideWithValue(repository),
        contactSourcesProvider.overrideWithValue([source]),
        tomUserInfoEnricherProvider.overrideWithValue(_NoEnricher()),
        phonebookResolverProvider.overrideWithValue(_NoPhonebook()),
      ],
    );
    final refresh = container
        .read(contactSyncServiceProvider(_userId))
        .refresh();
    await Future<void>.delayed(Duration.zero);

    container.dispose();
    source.answer.complete([
      const SourcedContact(
        matrixId: '@a:server',
        value: ContactSourceValue(
          kind: ContactSourceKind.matrixRoomMember,
          displayName: 'Alice',
        ),
      ),
    ]);

    await expectLater(refresh, completes);
    expect(repository.store, isEmpty);
  });
}
