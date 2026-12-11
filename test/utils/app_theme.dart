import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

/// The theme the app hands to its MaterialApp in [brightness], built through
/// a real context (`ResponsiveUtils` is registered when missing).
Future<ThemeData> appThemeOf(WidgetTester tester, Brightness brightness) async {
  if (!getIt.isRegistered<ResponsiveUtils>()) {
    getIt.registerSingleton(ResponsiveUtils());
  }
  late ThemeData theme;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          final themes = TwakeThemes.buildThemes(context);
          theme = brightness == Brightness.dark ? themes.dark : themes.light;
          return const SizedBox();
        },
      ),
    ),
  );
  // Tear the probe down: the next MaterialApp then starts on this theme,
  // with no animation from the default one.
  await tester.pumpWidget(const SizedBox.shrink());
  return theme;
}
