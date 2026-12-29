import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list_view.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_appbar.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_tab_view_style.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';

import 'activity/activity_test_support.dart';
import 'chat_list/chat_list_header_test_harness.dart';

class _FakeClient extends Fake implements Client {
  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();
}

const _me = '@alice:example.org';
const _collapsingField = Key('navigation.collapsingSearchField');

const _contactsBody = Key('contacts_body');

Future<Rect> _contacts(
  WidgetTester tester, {
  double width = 390,
  double statusBar = 0,
}) async {
  tester.view.physicalSize = Size(width * 3, 900 * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(top: statusBar * 3);
  addTearDown(tester.view.reset);
  final searchMode = ValueNotifier(false);
  final focus = FocusNode();
  final text = TextEditingController();
  addTearDown(searchMode.dispose);
  addTearDown(focus.dispose);
  addTearDown(text.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWithValue(_FakeClient()),
        activeUserIdProvider.overrideWithValue(_me),
        matrixUserProfileProvider(
          _me,
        ).overrideWith((ref) async => const MatrixUserProfile(matrixId: _me)),
        personPresenceProvider(_me).overrideWith((ref) => Stream.value(null)),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            appBar: PreferredSize(
              preferredSize: ContactsTabViewStyle.preferredSizeAppBar(context),
              child: ContactsAppBar(
                isSearchModeNotifier: searchMode,
                searchFocusNode: focus,
                textEditingController: text,
              ),
            ),
            body: const SizedBox.expand(key: _contactsBody),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.getRect(find.byType(LinagoraSearchBar));
}

Future<Rect> _activity(WidgetTester tester, {bool wide = false}) async {
  await pumpActivityPage(
    tester,
    ActivityPageSetup(repository: FakeActivityRepository(), wide: wide),
  );
  return tester.getRect(find.byType(LinagoraSearchBar));
}

Future<Rect> _chats(WidgetTester tester) async {
  final open = ValueNotifier(false);
  addTearDown(open.dispose);
  await HeaderHarness.pump(
    tester,
    const HeaderView.phone(),
    buildView: (controller) => ChatListView(
      controller: controller,
      onTapBottomNavigation: (_) {},
      searchStyle: ChatListSearchStyle.collapsing,
      searchOpen: open,
      searchResults: const SizedBox(),
    ),
  );
  return tester.getRect(
    find.descendant(
      of: find.byKey(_collapsingField),
      matching: find.byType(LinagoraSearchBar),
    ),
  );
}

void main() {
  setUpHeaderTests();

  testWidgets('on a phone, the search bar of Contacts, Chats and Activity '
      'has the same top and height', (tester) async {
    final contacts = await _contacts(tester);
    final chats = await _chats(tester);
    final activity = await _activity(tester);

    expect(chats.top, contacts.top, reason: 'Chats vs Contacts top');
    expect(activity.top, contacts.top, reason: 'Activity vs Contacts top');
    expect(chats.height, contacts.height);
    expect(activity.height, contacts.height);
  });

  for (final (tab, pump) in [
    ('Contacts', _contacts),
    ('Chats', _chats),
    ('Activity', _activity),
  ]) {
    testWidgets('on a phone, the search bar of $tab is 8 pt under the header '
        'and keeps its 16 pt side margins', (tester) async {
      final field = await pump(tester);
      final screenWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;

      expect(field.top - tester.getRect(find.byType(TwakeAppBar)).bottom, 8);
      expect(field.left, 16);
      expect(field.right, screenWidth - 16);
    });
  }

  testWidgets('on a phone with a status bar, the Contacts header fits '
      'without overflow', (tester) async {
    final contacts = await _contacts(tester, statusBar: 59);

    expect(tester.takeException(), isNull);
    expect(contacts.top, 59 + 56 + 8);
    expect(contacts.height, 40);
    expect(
      tester.getTopLeft(find.byKey(_contactsBody)).dy,
      59 + 56 + 8 + 40 + 8,
    );
  });

  testWidgets('on a wide screen, Contacts keeps its 56 pt search region', (
    tester,
  ) async {
    final contacts = await _contacts(tester, width: 1300);

    expect(contacts.top, 60);
    expect(tester.getTopLeft(find.byKey(_contactsBody)).dy, 56 + 56);
  });

  testWidgets('on a wide screen, Activity keeps its 57 pt search region', (
    tester,
  ) async {
    final activity = await _activity(tester, wide: true);

    expect(activity.top, 60.5);
    expect(tester.getTopLeft(find.byType(FilterPills)).dy, 56 + 57);
  });
}
