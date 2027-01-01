import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/high_contrast/chosen_high_contrast.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../providers/fake_active_account.dart';

/// The root of the app as `main.dart` and `TwakeApp` build it, over the real
/// storage of the choices and a system that asks for high contrast or not.
class HighContrastApp {
  HighContrastApp(this.tester);

  final WidgetTester tester;
  late ProviderContainer container;

  static const _page = Key('page');

  static void registerResponsive() {
    if (getIt.isRegistered<ResponsiveUtils>()) return;
    getIt.registerSingleton(ResponsiveUtils());
  }

  void systemAsksForHighContrast(bool asks) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(highContrast: asks);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  /// Starts the app on a device that holds [stored].
  Future<void> start({
    Map<String, Object> stored = const {},
    Widget page = const SizedBox(),
  }) async {
    SharedPreferences.setMockInitialValues(stored);
    await restart(page: page);
  }

  /// Starts the app again: what the device holds is all that is kept.
  Future<void> restart({Widget page = const SizedBox()}) async {
    await tester.pumpWidget(const SizedBox());
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: activeAccountOverrides(null),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: ChosenHighContrast(
          child: ThemeBuilder(builder: (context, mode) => _app(mode, page)),
        ),
      ),
    );
    await settle();
  }

  Widget _app(ThemeMode mode, Widget page) => Builder(
    builder: (context) {
      final themes = TwakeThemes.buildThemes(context);
      return MaterialApp(
        themeMode: mode,
        theme: themes.light,
        darkTheme: themes.dark,
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: KeyedSubtree(key: _page, child: page),
      );
    },
  );

  /// Not `pumpAndSettle`: a preview of the settings may animate for ever.
  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> choose(bool enabled) async {
    container
        .read(displayPreferencesControllerProvider.notifier)
        .setHighContrast(enabled);
    await settle();
  }

  BuildContext get context => tester.element(find.byKey(_page));

  ThemeData get theme => Theme.of(context);

  bool get isHighContrast => MediaQuery.highContrastOf(context);
}
