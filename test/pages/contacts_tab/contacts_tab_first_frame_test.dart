import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart' as provider;
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/usecase/contacts/delete_third_party_contact_box_interactor.dart';
import 'package:twake_chat/domain/usecase/contacts/post_address_book_interactor.dart';
import 'package:twake_chat/domain/usecase/invitation/get_invitation_status_interactor.dart';
import 'package:twake_chat/domain/usecase/invitation/hive_delete_invitation_status_interactor.dart';
import 'package:twake_chat/domain/usecase/invitation/hive_get_invitation_status_interactor.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_tab.dart';
import 'package:twake_chat/pages/contacts_tab/empty_contacts_body.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../fake_client.dart';
import '../../providers/fake_active_account.dart';
import '../chat_list/chat_list_header_test_harness.dart' show FakeMatrixState;
import 'contacts_tab_view_bottom_bar_test.mocks.dart';

/// The session store already holds the address book (it is keepAlive and was
/// filled earlier in the session, e.g. on a previous visit of the tab).
class _LoadedContactsController extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const [
    UnifiedContact(
      matrixId: '@bob:server',
      canonicalDisplayName: 'Bob Builder',
      sources: [
        ContactSourceValue(
          kind: ContactSourceKind.tomAddressBook,
          displayName: 'Bob Builder',
        ),
      ],
    ),
  ]);

  @override
  Future<void> refresh({bool resolvePhonebook = false}) async {}
}

final _tapToRetry = lookupL10n(const Locale('en')).tapToRetry;

void main() {
  late ProviderContainer container;
  late ValueNotifier<bool> contactsTabVisible;

  setUp(() async {
    getIt
      ..registerSingleton<SearchRecentChatInteractor>(
        SearchRecentChatInteractor(),
      )
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<HiveGetInvitationStatusInteractor>(
        MockHiveGetInvitationStatusInteractor(),
      )
      ..registerSingleton<GetInvitationStatusInteractor>(
        MockGetInvitationStatusInteractor(),
      )
      ..registerSingleton<PostAddressBookInteractor>(
        MockPostAddressBookInteractor(),
      )
      ..registerSingleton<HiveDeleteInvitationStatusInteractor>(
        MockHiveDeleteInvitationStatusInteractor(),
      )
      ..registerSingleton<DeleteThirdPartyContactBoxInteractor>(
        MockDeleteThirdPartyContactBoxInteractor(),
      );
    contactsTabVisible = ValueNotifier(true);
  });

  tearDown(() async {
    container.dispose();
    contactsTabVisible.dispose();
    await getIt.reset();
  });

  /// Pumps the Contacts tab with the store already loaded. Only ONE frame is
  /// rendered: no settle, no extra pump.
  Future<void> pumpContactsTabFirstFrame(WidgetTester tester) async {
    final client = Client(
      'testclient',
      database: EventIdListDatabase(const []),
    );
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        ...activeAccountOverrides(client),
        contactsControllerProvider.overrideWith(_LoadedContactsController.new),
      ],
    );
    // Load the store before the tab exists, as another screen of the session
    // did; the pump only flushes the fake-clock microtasks.
    container.listen(contactsControllerProvider, (_, _) {});
    await tester.pump();
    expect(container.read(contactsControllerProvider).value, isNotEmpty);

    await tester.pumpWidget(
      provider.Provider<MatrixState>.value(
        value: FakeMatrixState(client),
        child: UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            // Inactive tabs are replaced by a SizedBox, like
            // AppAdaptiveScaffoldBodyView does on a tab switch.
            home: ValueListenableBuilder<bool>(
              valueListenable: contactsTabVisible,
              builder: (_, visible, _) =>
                  visible ? const ContactsTab() : const SizedBox(),
            ),
          ),
        ),
      ),
    );
  }

  void expectNoEmptyState() {
    expect(find.byType(EmptyContactBody), findsNothing);
    expect(find.text(_tapToRetry), findsNothing);
  }

  group('Contacts tab with contacts already loaded in the session', () {
    testWidgets('the first frame never shows the empty state with retry', (
      tester,
    ) async {
      await pumpContactsTabFirstFrame(tester);

      expectNoEmptyState();
    });

    testWidgets('the first frame already lists the loaded contacts', (
      tester,
    ) async {
      await pumpContactsTabFirstFrame(tester);

      expect(find.text('Bob Builder'), findsOneWidget);
    });

    testWidgets('no frame of the first visit shows the retry CTA', (
      tester,
    ) async {
      await pumpContactsTabFirstFrame(tester);
      for (var i = 0; i < 10; i++) {
        expectNoEmptyState();
        await tester.pump(const Duration(milliseconds: 50));
      }
      expectNoEmptyState();
      expect(find.text('Bob Builder'), findsOneWidget);
    });

    testWidgets(
      'coming back to the tab shows the contacts on the first frame, never the retry CTA',
      (tester) async {
        await pumpContactsTabFirstFrame(tester);
        await tester.pumpAndSettle();
        expect(find.text('Bob Builder'), findsOneWidget);

        // Chats tab: the Contacts tab is disposed.
        contactsTabVisible.value = false;
        await tester.pumpAndSettle();
        expect(find.byType(ContactsTab), findsNothing);

        // Back to Contacts: one frame only.
        contactsTabVisible.value = true;
        await tester.pump();

        expectNoEmptyState();
        expect(find.text('Bob Builder'), findsOneWidget);
      },
    );
  });
}
