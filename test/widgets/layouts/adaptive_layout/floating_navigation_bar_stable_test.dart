import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart' as provider;
import 'package:twake_chat/data/repository/activity/activity_repository.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/layouts/adaptive_layout/floating_navigation_bar.dart';
import 'package:twake_chat/widgets/layouts/enum/adaptive_destinations_enum.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

import '../../../fake_client.dart';
import '../../../pages/activity/activity_test_support.dart';
import '../../../pages/chat_list/chat_list_header_test_harness.dart'
    show FakeMatrixState;
import '../../../providers/fake_active_account.dart';
import '../../../utils/app_theme.dart';

/// The phone bar: Settings opens from the account avatar, outside the bar.
const _barTabs = [
  AdaptiveDestinationEnum.contacts,
  AdaptiveDestinationEnum.rooms,
  AdaptiveDestinationEnum.activity,
];

const _screens = [Size(402, 874), Size(320, 568)];

/// The phone bar on [_Bar.tab], with the search at the top of the list: no
/// search button at the bottom, on Chats either.
class _Bar {
  final tab = ValueNotifier(AdaptiveDestinationEnum.rooms);
  final searchButtonShown = ValueNotifier(false);
  final searchOpen = ValueNotifier(false);
  final searchQuery = TextEditingController();

  void dispose() {
    tab.dispose();
    searchButtonShown.dispose();
    searchOpen.dispose();
    searchQuery.dispose();
  }
}

Future<_Bar> _pumpBar(
  WidgetTester tester,
  Size screen,
  Brightness brightness,
) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = Client('testclient', database: EventIdListDatabase(const []));
  final repository = FakeActivityRepository();
  addTearDown(repository.close);
  final bar = _Bar();
  addTearDown(bar.dispose);
  final theme = await appThemeOf(tester, brightness);
  await tester.pumpWidget(
    provider.Provider<MatrixState>.value(
      value: FakeMatrixState(client),
      child: UncontrolledProviderScope(
        container: ProviderContainer.test(
          retry: (_, _) => null,
          overrides: [
            ...activeAccountOverrides(client),
            activityRepositoryProvider.overrideWithValue(repository),
          ],
        ),
        child: MaterialApp(
          theme: theme,
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            extendBody: true,
            bottomNavigationBar: FloatingSearchButtonShown(
              notifier: bar.searchButtonShown,
              child: ValueListenableBuilder(
                valueListenable: bar.tab,
                builder: (context, tab, _) {
                  final chats = tab == AdaptiveDestinationEnum.rooms;
                  return FloatingNavigationBar(
                    destinations: _barTabs,
                    selected: tab,
                    onDestinationSelected: (_) {},
                    searchOpen: chats ? bar.searchOpen : null,
                    searchQuery: chats ? bar.searchQuery : null,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return bar;
}

Rect _tabsCapsule(WidgetTester tester) => tester.getRect(
  find
      .ancestor(
        of: find.byKey(AdaptiveDestinationEnum.contacts.navigationKey),
        matching: find.byType(FloatingCapsule),
      )
      .first,
);

/// The capsule, then the slot of each tab.
List<Rect> _layout(WidgetTester tester) => [
  _tabsCapsule(tester),
  for (final tab in _barTabs) tester.getRect(find.byKey(tab.navigationKey)),
];

/// The tabs whose label is in the selected colour.
List<AdaptiveDestinationEnum> _selected(WidgetTester tester, Color primary) => [
  for (final tab in _barTabs)
    if (tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(tab.navigationKey),
                matching: find.byType(Text),
              ),
            )
            .style
            ?.color ==
        primary)
      tab,
];

void main() {
  for (final (brightness, tokens) in [
    (Brightness.light, TwakeUiColors.light),
    (Brightness.dark, TwakeUiColors.dark),
  ]) {
    for (final screen in _screens) {
      testWidgets('the tab bar keeps one length on every tab of a '
          '${screen.width.toInt()} wide phone (${brightness.name})', (
        tester,
      ) async {
        final bar = await _pumpBar(tester, screen, brightness);
        final layouts = <AdaptiveDestinationEnum, List<Rect>>{};
        for (final tab in AdaptiveDestinationEnum.values) {
          bar.tab.value = tab;
          await tester.pumpAndSettle();
          layouts[tab] = _layout(tester);
          expect(_selected(tester, tokens.primary.main), [
            if (_barTabs.contains(tab)) tab,
          ], reason: '$tab');
        }

        for (final layout in layouts.values) {
          expect(layout, layouts[AdaptiveDestinationEnum.rooms]);
        }
      });
    }
  }
}
