import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:twake_chat/data/local/personalization/display_preferences_repository.provider.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import '../../../domain/analytics/support/analytics_fakes.dart';
import '../../../providers/personalization/fake_display_preferences_repository.dart';

const phone = Size(390, 844);

/// The measurement of an account: [stored] is what its account data already
/// holds, [hasSideService] says whether its well-known names one. The device
/// holds the display choices (search at the top), and [snapshotWeek] when the
/// settings snapshot was last told. It is the Thursday 10 December 2026, ISO
/// week 2026-W50.
class ConsentHarness {
  ConsentHarness({
    AnalyticsConsent? stored,
    bool hasSideService = true,
    String? snapshotWeek,
    this.locale = const Locale('en'),
    this.userId = '@me:example.com',
  }) : store = FakeConsentStore(stored),
       device = FakeDeviceStore(snapshotWeek: snapshotWeek),
       sender = FakeSender() {
    service = AnalyticsService(
      consent: store,
      device: device,
      sender: hasSideService ? sender : null,
      now: () => DateTime.utc(2026, 12, 10, 9),
    );
  }

  final Locale locale;

  /// The account in use.
  final String userId;
  final FakeConsentStore store;
  final FakeDeviceStore device;
  final FakeSender sender;
  final preferences = FakeDisplayPreferencesRepository(
    stored: const DisplayPreferencesState(
      searchStyle: ChatListSearchStyle.collapsing,
    ),
  );
  late final AnalyticsService service;
  late ProviderContainer _container;

  List<Override> get overrides => [
    _active.overrideWith(() => _ActiveAccount(this)),
    activeMatrixClientProvider.overrideWith(
      (ref) => _Account(ref.watch(_active).userId),
    ),
    displayPreferencesRepositoryProvider.overrideWithValue(preferences),
    analyticsServiceProvider.overrideWith((ref) async {
      final account = ref.watch(_active);
      await account.service.start();
      return account.service;
    }),
  ];

  /// Makes [other] the active account, as an account switch does: its client
  /// and its service replace the ones of this harness. Once pumped only; the
  /// other one can switch back in turn.
  Future<void> switchTo(WidgetTester tester, ConsentHarness other) async {
    final container = _container;
    other._container = container;
    container.read(_active.notifier).use(other);
    await tester.pumpAndSettle();
  }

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
        key: ObjectKey(this),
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
    _container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await tester.pump();
  }
}

AnalyticsConsent consent({required bool granted}) =>
    AnalyticsConsent(granted: granted, at: DateTime.utc(2026, 12, 10));

/// The `settings_snapshot` events the sender was given, in order.
extension SnapshotsSent on ConsentHarness {
  List<Map<String, Object?>> get snapshots => [
    for (final batch in sender.batches)
      for (final event in batch)
        if (event.name == 'settings_snapshot') event.properties,
  ];
}

class _Account extends Fake implements Client {
  _Account(this.userID);

  @override
  final String? userID;
}

/// The account in use, which [ConsentHarness.switchTo] changes during a test.
final _active = NotifierProvider<_ActiveAccount, ConsentHarness>(
  () => throw StateError('overridden by ConsentHarness.overrides'),
);

class _ActiveAccount extends Notifier<ConsentHarness> {
  _ActiveAccount(this._first);

  final ConsentHarness _first;

  @override
  ConsentHarness build() => _first;

  void use(ConsentHarness account) => state = account;
}
