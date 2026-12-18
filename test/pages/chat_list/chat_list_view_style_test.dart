import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/pages/chat_list/chat_list_view_style.dart';

import '../../utils/app_theme.dart';

// Swipe actions of a chat row: the action that undoes a state is neutral
// (secondary), the one that sets it is coloured.

Future<BuildContext> _contextUnder(WidgetTester tester, Brightness b) async {
  final theme = await appThemeOf(tester, b);
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Builder(
        builder: (c) {
          ctx = c;
          return const SizedBox();
        },
      ),
    ),
  );
  return ctx;
}

void main() {
  for (final (name, brightness, tw) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    group('swipe action colours, $name', () {
      testWidgets('unmuting a muted room is neutral (secondary)', (
        tester,
      ) async {
        final ctx = await _contextUnder(tester, brightness);

        final colors = ChatListViewStyle.muteSlidableColors(ctx, true);

        expect(colors.background, tw.secondary.main);
        expect(colors.foreground, tw.secondary.contrastText);
      });

      testWidgets('muting a room is coloured (primary)', (tester) async {
        final ctx = await _contextUnder(tester, brightness);

        final colors = ChatListViewStyle.muteSlidableColors(ctx, false);

        expect(colors.background, tw.primary.main);
        expect(colors.foreground, tw.primary.contrastText);
      });

      testWidgets('unpinning is neutral, pinning is success', (tester) async {
        final ctx = await _contextUnder(tester, brightness);

        final unpin = ChatListViewStyle.pinSlidableColors(ctx, true);
        final pin = ChatListViewStyle.pinSlidableColors(ctx, false);

        expect(unpin.background, tw.secondary.main);
        expect(pin.background, tw.success.main);
        expect(pin.foreground, tw.success.contrastText);
      });

      testWidgets('marking read is neutral, marking unread is info', (
        tester,
      ) async {
        final ctx = await _contextUnder(tester, brightness);

        final read = ChatListViewStyle.readSlidableColors(ctx, true);
        final unread = ChatListViewStyle.readSlidableColors(ctx, false);

        expect(read.background, tw.secondary.main);
        expect(unread.background, tw.info.main);
        expect(unread.foreground, tw.info.contrastText);
      });
    });
  }
}
