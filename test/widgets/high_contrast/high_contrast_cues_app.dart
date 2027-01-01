import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

/// One look of the app to pump a control in.
class CuesLook {
  const CuesLook(
    this.brightness, {
    this.highContrast = true,
    this.textScale = 1,
    this.platform = TargetPlatform.android,
  });

  final Brightness brightness;
  final bool highContrast;
  final double textScale;
  final TargetPlatform platform;
}

/// Pumps a control on a card of the real theme, in a [CuesLook].
class CuesApp {
  CuesApp(this.tester);

  final WidgetTester tester;

  static const _card = Key('card');

  Future<void> pump(CuesLook look, Widget child) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view).copyWith(
          highContrast: look.highContrast,
          textScaler: TextScaler.linear(look.textScale),
        ),
        child: Builder(
          builder: (context) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: TwakeThemes.buildTheme(
              context,
              look.brightness,
            ).copyWith(platform: look.platform),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: _Card(key: _card, child: child),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  BuildContext get context => tester.element(find.byKey(_card));

  ColorScheme get scheme => Theme.of(context).colorScheme;

  /// The shape of the first [Material] inside [finder].
  ShapeBorder? materialShapeIn(Finder finder) => tester
      .widget<Material>(
        find.descendant(of: finder, matching: find.byType(Material)).first,
      )
      .shape;
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
    body: Center(child: child),
  );
}
