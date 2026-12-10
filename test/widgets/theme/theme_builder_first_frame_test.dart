import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

// The stored theme is loaded before runApp and handed to ThemeBuilder as
// `initialThemeMode`: the first frame already uses it, no flash of the
// system theme.

void main() {
  testWidgets('the first frame uses the stored mode, not the system one', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'light'});
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final modes = <ThemeMode>[];

    await tester.pumpWidget(
      // Function.apply: compiles before `initialThemeMode` exists (the
      // pre-commit analysis refuses a red that does not compile). Once the
      // parameter is there, call `ThemeBuilder(initialThemeMode: ...)`.
      Function.apply(ThemeBuilder.new, [], {
            #initialThemeMode: ThemeMode.light,
            #builder:
                (BuildContext context, ThemeMode themeMode, Color? color) {
                  modes.add(themeMode);
                  return const SizedBox();
                },
          })
          as Widget,
    );

    expect(modes.first, ThemeMode.light);
    await tester.pumpAndSettle();
    expect(modes, everyElement(ThemeMode.light));
  });
}
