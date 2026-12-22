import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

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
  await tester.pumpWidget(const SizedBox.shrink());
  return theme;
}
