import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/thread/unread_thread_banner.dart';

import '../../../utils/app_theme.dart';

/// Need (Clément, 2026-11-29): the thread icon of the app is the one of the
/// web (twake-space-chat `Thread` in src/ds/icons.tsx, Figma « lin_thread »),
/// in primary, on the « new replies in a thread » banner too. Primary is the
/// one of the mode in use (Twake UI colours, light and dark).
void main() {
  for (final (name, brightness, tokens) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    testWidgets('the banner shows the web thread icon in $name primary', (
      tester,
    ) async {
      final theme = await appThemeOf(tester, brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: UnreadThreadBanner(onOpen: () {})),
        ),
      );
      await tester.pumpAndSettle();

      final icon = find.byWidgetPredicate(
        (widget) =>
            widget is SvgPicture &&
            widget.bytesLoader is SvgAssetLoader &&
            (widget.bytesLoader as SvgAssetLoader).assetName ==
                Assets.images.icThread.path,
      );
      expect(icon, findsOneWidget);
      expect(
        tester.widget<SvgPicture>(icon).colorFilter,
        ColorFilter.mode(tokens.primary.main, BlendMode.srcIn),
      );
    });
  }
}
