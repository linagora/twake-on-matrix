import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pin_code_text_field/pin_code_text_field.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/lock_screen.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:twake_chat/widgets/twake_app_lock.dart';

void main() {
  const mask = '\u25CF';

  setUp(() {
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    FlutterSecureStorage.setMockInitialValues({SettingKeys.appLockKey: '1234'});
  });

  tearDown(() => getIt.reset());

  Future<void> openLocked(
    WidgetTester tester, {
    required ThemeMode appTheme,
    required Brightness system,
  }) async {
    SharedPreferences.setMockInitialValues({'theme_mode': appTheme.name});
    tester.platformDispatcher.platformBrightnessTestValue = system;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    // A phone, so that the lock screen is not in its column layout.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The router of the app registers a callback of its own.
    final dispatcher = RootBackButtonDispatcher()
      ..addCallback(() async => false);
    await tester.pumpWidget(
      ThemeBuilder(
        initialThemeMode: appTheme,
        builder: (_, themeMode) => MaterialApp(
          themeMode: themeMode,
          home: const SizedBox(),
          builder: (_, _) => TwakeAppLock(
            dispatcher: dispatcher,
            initiallyEnabled: true,
            child: const Text('chats'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ThemeData lockTheme(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(PinCodeTextField)));

  BoxDecoration box(WidgetTester tester, int index) =>
      tester
              .widget<Container>(
                find.byKey(ValueKey<String>('container$index')),
              )
              .decoration!
          as BoxDecoration;

  Color borderColor(WidgetTester tester, int index) =>
      box(tester, index).border!.top.color;

  Future<void> enterPin(WidgetTester tester, String pin) async {
    await tester.enterText(find.byType(EditableText), pin);
    await tester.pumpAndSettle();
  }

  group('theme', () {
    for (final (appTheme, system, expected) in [
      (ThemeMode.dark, Brightness.light, Brightness.dark),
      (ThemeMode.light, Brightness.dark, Brightness.light),
      (ThemeMode.system, Brightness.dark, Brightness.dark),
      (ThemeMode.system, Brightness.light, Brightness.light),
    ]) {
      testWidgets(
        'app ${appTheme.name}, system ${system.name}: ${expected.name}',
        (tester) async {
          await openLocked(tester, appTheme: appTheme, system: system);

          expect(lockTheme(tester).brightness, expected);
        },
      );
    }

    testWidgets('follows a theme change while it is shown', (tester) async {
      await openLocked(
        tester,
        appTheme: ThemeMode.light,
        system: Brightness.light,
      );

      await ThemeController.of(
        tester.element(find.byType(LockScreen)),
      ).setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();

      expect(lockTheme(tester).brightness, Brightness.dark);
    });
  });

  for (final (mode, system) in [
    (ThemeMode.light, Brightness.light),
    (ThemeMode.dark, Brightness.dark),
  ]) {
    group('PIN boxes, ${mode.name}', () {
      testWidgets('show one readable mask per entered digit', (tester) async {
        await openLocked(tester, appTheme: mode, system: system);
        expect(find.text(mask), findsNothing);

        await enterPin(tester, '12');

        expect(find.text(mask), findsNWidgets(2));
        expect(find.text('1'), findsNothing);
        final fill = box(tester, 0).color!;
        final maskColor = tester
            .renderObject<RenderParagraph>(find.text(mask).first)
            .text
            .style!
            .color!;
        expect(
          _contrast(Color.alphaBlend(maskColor, fill), fill),
          greaterThan(4.5),
        );
      });

      testWidgets('use the theme and mark the box to fill', (tester) async {
        await openLocked(tester, appTheme: mode, system: system);
        final colors = lockTheme(tester).colorScheme;

        await enterPin(tester, '1');

        expect(box(tester, 0).color, colors.surfaceContainer);
        expect(borderColor(tester, 0), colors.outline);
        expect(borderColor(tester, 1), colors.primary);
        expect(borderColor(tester, 2), colors.outline);
      });

      testWidgets('turn to the error colour on a wrong PIN', (tester) async {
        await openLocked(tester, appTheme: mode, system: system);

        await enterPin(tester, '9999');

        expect(find.text('chats'), findsNothing);
        expect(find.text(mask), findsNothing);
        expect(borderColor(tester, 0), lockTheme(tester).colorScheme.error);
      });
    });
  }

  testWidgets('the right PIN still unlocks the app', (tester) async {
    await openLocked(
      tester,
      appTheme: ThemeMode.dark,
      system: Brightness.light,
    );

    await enterPin(tester, '1234');

    expect(find.byType(LockScreen), findsNothing);
    expect(find.text('chats'), findsOneWidget);
  });
}

double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}
