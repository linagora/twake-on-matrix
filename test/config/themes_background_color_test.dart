import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  Future<Color> settledBackgroundColor(
    WidgetTester tester,
    ThemeMode mode,
  ) async {
    late ({ThemeData light, ThemeData dark}) themes;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            themes = TwakeThemes.buildThemes(context);
            return const SizedBox();
          },
        ),
      ),
    );
    late Color color;
    await tester.pumpWidget(
      MaterialApp(
        theme: themes.light,
        darkTheme: themes.dark,
        themeMode: mode,
        home: Builder(
          builder: (context) {
            color = TwakeThemes.backgroundColor(context);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return color;
  }

  group('TwakeThemes.backgroundColor', () {
    testWidgets('is background.default of the light Twake UI colours in the '
        'light mode', (tester) async {
      expect(
        await settledBackgroundColor(tester, ThemeMode.light),
        TwakeUiColors.light.background.defaultColor,
      );
    });

    testWidgets('is background.default of the dark Twake UI colours in the '
        'dark mode', (tester) async {
      expect(
        await settledBackgroundColor(tester, ThemeMode.dark),
        TwakeUiColors.dark.background.defaultColor,
      );
    });
  });
}
