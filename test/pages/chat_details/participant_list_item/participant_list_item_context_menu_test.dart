import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/participant_list_item/mobile_context_menu_overlay.dart';
import 'package:twake_chat/pages/chat_details/participant_list_item/participant_list_item.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'participant_list_item_presence_test.mocks.dart';

const _phone = Size(390, 844);

void _usePhoneScreen(WidgetTester tester) {
  PlatformInfos.isTestingForIOS = true;
  addTearDown(() => PlatformInfos.isTestingForIOS = false);
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 47);
  tester.view.viewPadding = const FakeViewPadding(top: 47);
  addTearDown(tester.view.reset);
}

MockUser _memberManagedByAdmin() {
  final room = MockRoom();
  when(room.ownPowerLevel).thenReturn(PowerLevel(100));
  when(room.canBan).thenReturn(true);
  final member = MockUser();
  when(member.id).thenReturn('@alice:server');
  when(member.room).thenReturn(room);
  when(member.powerLevel).thenReturn(PowerLevel(0));
  when(member.membership).thenReturn(Membership.join);
  when(member.calcDisplayname()).thenReturn('Alice');
  return member;
}

/// Pushes the app down by a band of [bandHeight] that takes the top inset,
/// as `MiniCallHost` does.
Widget _belowBand(double bandHeight, BuildContext context, Widget? child) {
  return Column(
    children: [
      SizedBox(height: bandHeight),
      Expanded(
        child: MediaQuery(
          data: MediaQuery.of(context).removePadding(removeTop: true),
          child: child!,
        ),
      ),
    ],
  );
}

Widget _memberRowApp(MockUser member, double bandHeight) {
  return UncontrolledProviderScope(
    container: ProviderContainer.test(retry: (_, _) => null),
    child: Builder(
      builder: (context) => MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: TwakeThemes.buildTheme(context, Brightness.light, null),
        builder: bandHeight == 0
            ? null
            : (context, child) => _belowBand(bandHeight, context, child),
        home: Scaffold(
          body: ParticipantListItem(member, onRemoveMember: (_) {}),
        ),
      ),
    ),
  );
}

/// Long-presses a member row, as an admin, in an app pushed down by a band of
/// [bandHeight].
Future<({Rect item, Rect menu})> _openMenu(
  WidgetTester tester, {
  double bandHeight = 0,
}) async {
  _usePhoneScreen(tester);
  await tester.pumpWidget(_memberRowApp(_memberManagedByAdmin(), bandHeight));
  await tester.pump();
  await tester.longPress(find.text('Alice'));
  await tester.pumpAndSettle();

  final item = tester.getRect(
    find.descendant(
      of: find.byType(MobileContextMenuOverlay),
      matching: find.byType(Hero),
    ),
  );
  return (item: item, menu: tester.getRect(find.byType(Card)));
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('the floating item is centered on screen', (tester) async {
    final shown = await _openMenu(tester);

    expect(shown.item.center.dy, closeTo(_phone.height / 2, 0.5));
    expect(shown.item.center.dx, closeTo(_phone.width / 2, 0.5));
  });

  testWidgets('the menu opens right under the floating item', (tester) async {
    final shown = await _openMenu(tester);

    expect(shown.menu.top, closeTo(shown.item.bottom + 8, 0.5));
  });

  testWidgets('under a call band the floating item is centered below it', (
    tester,
  ) async {
    final shown = await _openMenu(tester, bandHeight: 80);

    expect(shown.item.center.dy, closeTo(80 + (_phone.height - 80) / 2, 0.5));
  });

  testWidgets('under a call band the menu opens right under the item', (
    tester,
  ) async {
    final shown = await _openMenu(tester, bandHeight: 80);

    expect(shown.menu.top, closeTo(shown.item.bottom + 8, 0.5));
  });
}
