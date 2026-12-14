import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/domain/presence/repositories/presence_repository.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_notifications/settings_notifications.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_notifications/settings_notifications_view.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

class _FakeClient extends Fake implements Client {
  _FakeClient({required this.allPushNotificationsMuted});

  @override
  final bool allPushNotificationsMuted;

  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();

  final List<bool> muteCalls = [];
  bool muteFails = false;

  @override
  Future<void> setMuteAllPushNotifications(bool muted) async {
    if (muteFails) throw Exception('server refused');
    muteCalls.add(muted);
  }
}

class _FakePresenceRepository implements PresenceRepository {
  final published = <bool>[];

  @override
  Stream<PersonPresence?> watchPresence(
    String userId, {
    required bool readFromServer,
  }) => const Stream.empty();

  @override
  Future<void> publishDoNotDisturb({required bool isOn}) async =>
      published.add(isOn);
}

class _FakeController extends Fake implements SettingsNotificationsController {
  @override
  bool? getNotificationSetting(NotificationSettingsItem item) => true;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeController';
}

void main() {
  late _FakePresenceRepository presenceRepository;

  setUp(() {
    presenceRepository = _FakePresenceRepository();
    GetIt.instance.registerSingleton(ResponsiveUtils());
  });

  tearDown(() => GetIt.instance.reset());

  Future<_FakeClient> pumpView(
    WidgetTester tester, {
    required bool muted,
    bool muteFails = false,
    Locale locale = const Locale('en'),
  }) async {
    final client = _FakeClient(allPushNotificationsMuted: muted)
      ..muteFails = muteFails;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          matrixClientProvider.overrideWithValue(client),
          publishDoNotDisturbUseCaseProvider.overrideWithValue(
            PublishDoNotDisturbUseCase(presenceRepository),
          ),
        ],
        child: MaterialApp(
          navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: locale,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: SettingsNotificationsView(_FakeController()),
        ),
      ),
    );
    await tester.pump();
    return client;
  }

  Finder masterSwitchFinder() => find.byType(SwitchListTile).first;

  SwitchListTile masterSwitch(WidgetTester tester) =>
      tester.widget<SwitchListTile>(masterSwitchFinder());

  Finder textInMasterSwitch(String text) =>
      find.descendant(of: masterSwitchFinder(), matching: find.text(text));

  testWidgets('notifications on: the switch is on, labelled Notifications', (
    tester,
  ) async {
    await pumpView(tester, muted: false);

    expect(masterSwitch(tester).value, isTrue);
    expect(
      textInMasterSwitch(lookupL10n(const Locale('en')).notifications),
      findsOneWidget,
    );
  });

  testWidgets(
    'notifications muted: the switch is off, the label does not change',
    (tester) async {
      await pumpView(tester, muted: true);

      expect(masterSwitch(tester).value, isFalse);
      expect(
        textInMasterSwitch(lookupL10n(const Locale('en')).notifications),
        findsOneWidget,
      );
      expect(find.byType(SwitchListTile), findsOneWidget);
    },
  );

  testWidgets('in Spanish, the switch is labelled with the translated key', (
    tester,
  ) async {
    const es = Locale('es');
    await pumpView(tester, muted: false, locale: es);

    expect(masterSwitch(tester).value, isTrue);
    expect(textInMasterSwitch(lookupL10n(es).notifications), findsOneWidget);
  });

  for (final muted in [false, true]) {
    testWidgets('tapping the switch sets mute to ${!muted}', (tester) async {
      final client = await pumpView(tester, muted: muted);

      await tester.tap(masterSwitchFinder());
      await tester.pumpAndSettle();

      expect(client.muteCalls, [!muted]);
      expect(presenceRepository.published, [!muted]);
    });
  }

  testWidgets('a refused mute publishes nothing', (tester) async {
    await pumpView(tester, muted: false, muteFails: true);

    await tester.tap(masterSwitchFinder());
    await tester.pumpAndSettle();

    expect(presenceRepository.published, isEmpty);
  });
}
