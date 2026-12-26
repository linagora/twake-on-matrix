import 'package:dartz/dartz.dart';

import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/presentation/mixins/contacts_view_controller_mixin.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_success.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';

import 'contacts_view_controller_mixin_test.mocks.dart';

class InvitationGatedContactsViewController with ContactsViewControllerMixin {
  @override
  bool isInvitationEnabled = false;

  @override
  bool get enableRecentContacts => false;
}

@GenerateNiceMocks([
  MockSpec<BuildContext>(),
  MockSpec<Client>(),
  MockSpec<MatrixLocalizations>(),
])
void main() {
  group('ContactsViewControllerMixin (unified store)', () {
    const alice = '@alice:domain.com';
    const bob = '@bob:domain.com';

    late InvitationGatedContactsViewController controller;

    List<String?> matrixIdsOf(Either<Failure, Success> state) =>
        state
            .getSuccessOrNull<GetPresentationContactsSuccess>()
            ?.contacts
            .map((contact) => (contact as PresentationContact).matrixId)
            .toList() ??
        [];

    void refreshAllContacts() => controller.refreshAllContacts(
      context: MockBuildContext(),
      client: MockClient(),
      matrixLocalizations: MockMatrixLocalizations(),
    );

    setUp(() {
      getIt.registerSingleton<SearchRecentChatInteractor>(
        SearchRecentChatInteractor(),
      );
      controller = InvitationGatedContactsViewController();
      controller.setUnifiedContactsForTest(const [
        UnifiedContact(
          matrixId: bob,
          canonicalDisplayName: 'Bob',
          sources: [
            ContactSourceValue(
              kind: ContactSourceKind.tomAddressBook,
              displayName: 'Bob',
            ),
          ],
        ),
        UnifiedContact(
          matrixId: alice,
          canonicalDisplayName: 'Alice',
          sources: [
            ContactSourceValue(
              kind: ContactSourceKind.phonebook,
              displayName: 'Alice',
            ),
          ],
        ),
      ]);
    });

    tearDown(() async {
      controller.disposeContactsMixin();
      await getIt.reset();
    });

    test(
      'refreshAllContacts_whenInvitationsAreDisabled_listsOnlyMatrixUsers',
      () {
        controller.isInvitationEnabled = false;

        refreshAllContacts();

        expect(
          matrixIdsOf(controller.presentationPhonebookContactNotifier.value),
          [alice],
        );
        expect(matrixIdsOf(controller.presentationContactNotifier.value), [
          bob,
        ]);
      },
    );

    test('refreshAllContacts_splitsMergedStoreIntoBothSections', () {
      controller.isInvitationEnabled = true;

      refreshAllContacts();

      expect(
        matrixIdsOf(controller.presentationPhonebookContactNotifier.value),
        [alice],
      );
      expect(matrixIdsOf(controller.presentationContactNotifier.value), [bob]);
    });

    test(
      'refreshAllContacts_whenInvitationsBecomeEnabled_listsInvitableContacts',
      () {
        refreshAllContacts();
        controller.isInvitationEnabled = true;

        refreshAllContacts();

        expect(
          matrixIdsOf(controller.presentationPhonebookContactNotifier.value),
          [alice],
        );
      },
    );
  });
}
