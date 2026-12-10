import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import '../../../domain/analytics/support/analytics_fakes.dart';

const phone = Size(390, 844);

/// The measurement of an account: [stored] is what its account data already
/// holds, [hasSideService] says whether its well-known names one.
class ConsentHarness {
  ConsentHarness({
    AnalyticsConsent? stored,
    bool hasSideService = true,
    this.locale = const Locale('en'),
  }) : store = FakeConsentStore(stored),
       sender = FakeSender() {
    service = AnalyticsService(
      consent: store,
      sender: hasSideService ? sender : null,
    );
  }

  final Locale locale;
  final FakeConsentStore store;
  final FakeSender sender;
  late final AnalyticsService service;

  List<Override> get overrides => [
    analyticsServiceProvider.overrideWith((ref) async {
      await service.start();
      return service;
    }),
  ];

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    Size size = phone,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: locale,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: home,
        ),
      ),
    );
    await tester.pump();
  }
}

AnalyticsConsent consent({required bool granted}) =>
    AnalyticsConsent(granted: granted, at: DateTime.utc(2026, 12, 10));
