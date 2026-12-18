import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:just_audio/just_audio.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_host.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_screen.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/android_call_screen.dart';
import 'package:twake_chat/utils/call_ring_notification.dart';
import 'package:twake_chat/utils/navigator_built_observer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/lock_screen.dart';
import 'package:twake_chat/widgets/twake_app_lock.dart';

import '../../../domain/call/fake_call_repository.dart';
import '../call_controller_test.dart' show summaryWithFoci;

final _ring = CallRing(
  eventId: r'$ring',
  room: const CallRoom('!dm:hs.test'),
  senderId: '@alice:hs.test',
  isVideo: false,
  expiresAt: DateTime(2100),
  roomName: 'Alice',
  isDirect: true,
);

class _FakePlayer extends Fake implements AudioPlayer {
  _FakePlayer({required this.appliesSessionAttributes});

  /// Whether the player follows the shared audio session attributes.
  final bool appliesSessionAttributes;

  final calls = <String>[];

  @override
  Future<void> setAndroidAudioAttributes(
    AndroidAudioAttributes audioAttributes,
  ) async => calls.add('attributes ${audioAttributes.usage}');

  @override
  Future<void> setLoopMode(LoopMode mode) async => calls.add('loop $mode');

  @override
  Future<Duration?> setAudioSource(
    AudioSource audioSource, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    calls.add('source ${(audioSource as UriAudioSource).uri}');
    return null;
  }

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> dispose() async => calls.add('dispose');
}

class _Host {
  final repository = FakeCallRepository();
  final players = <_FakePlayer>[];
}

Future<_Host> _pumpHost(WidgetTester tester) async {
  final host = _Host();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final navigatorKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        callRepositoryProvider.overrideWithValue(host.repository),
        activeMatrixClientProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        builder: (context, child) => IncomingCallHost(
          navigatorKey: navigatorKey,
          callNavigatorKey: GlobalKey<NavigatorState>(),
          backButtonDispatcher: RootBackButtonDispatcher(),
          createPlayer: ({androidApplyAudioAttributes = true}) =>
              (host.players..add(
                    _FakePlayer(
                      appliesSessionAttributes: androidApplyAudioAttributes,
                    ),
                  ))
                  .last,
          child: child!,
        ),
        home: const Scaffold(body: Text('chats')),
      ),
    ),
  );
  return host;
}

void main() {
  group('push rules', _pushRuleTests);
  group('banner', _bannerTests);
  group('ringtone', _ringtoneTests);
  group('notification', _notificationTests);
  group('app lock', _appLockTests);
}

/// The app on screen, as when a user sees it.
List<Object?> _recordCancels(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final cancelled = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (call) async {
      if (call.method == 'cancel') cancelled.add(call.arguments);
      return null;
    },
  );
  return cancelled;
}

/// Through the states Flutter passes between them.
void _pause(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void _resume(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

final _cancelOfTheRing = [
  containsPair('id', CallRingNotification.idOf(_ring.eventId)),
];

void _notificationTests() {
  testWidgets('aRingTheAppRings_stopsItsPushNotification', (tester) async {
    // Arrange
    final cancelled = _recordCancels(tester);
    final host = await _pumpHost(tester);

    // Act
    host.repository.rings.add([_ring]);
    await tester.pump();

    // Assert
    expect(cancelled, _cancelOfTheRing);
  });

  testWidgets('aRingSyncedWhileTheAppIsPaused_keepsItsPushNotification', (
    tester,
  ) async {
    // Arrange
    final cancelled = _recordCancels(tester);
    final host = await _pumpHost(tester);
    _pause(tester);

    // Act
    host.repository.rings.add([_ring]);
    await tester.pump();

    // Assert
    expect(cancelled, isEmpty);
    expect(host.players, isEmpty);
  });

  testWidgets('theAppBackOnScreenWhileItRings_stopsItsPushNotification', (
    tester,
  ) async {
    // Arrange
    final cancelled = _recordCancels(tester);
    final host = await _pumpHost(tester);
    _pause(tester);
    host.repository.rings.add([_ring]);
    await tester.pump();

    // Act
    _resume(tester);
    await tester.pump();

    // Assert
    expect(cancelled, _cancelOfTheRing);
    expect(host.players.single.calls.last, 'play');
  });
}

void _pushRuleTests() {
  testWidgets('mount_setsTheRingPushRulesOnce', (tester) async {
    // Act
    final host = await _pumpHost(tester);
    await tester.pump();

    // Assert
    expect(
      host.repository.calls.where((call) => call == 'ensureCallRingPushRules'),
      hasLength(1),
    );
  });
}

void _bannerTests() {
  testWidgets('aRing_showsOverTheAppUntilDeclined', (tester) async {
    // Arrange
    final host = await _pumpHost(tester);
    expect(find.byKey(const Key('incoming-call')), findsNothing);

    // Act
    host.repository.rings.add([_ring]);
    await tester.pump();

    // Assert
    expect(find.text('chats'), findsOneWidget);
    expect(find.byKey(const Key('incoming-call')), findsOneWidget);

    // Act
    await tester.tap(find.byKey(const Key('decline-call')));
    await tester.pump();

    // Assert
    expect(find.byKey(const Key('incoming-call')), findsNothing);
    expect(host.repository.calls, contains(r'decline $ring'));
  });

  testWidgets('aRingThatStopsElsewhere_goes', (tester) async {
    // Arrange
    final host = await _pumpHost(tester);
    host.repository.rings.add([_ring]);
    await tester.pump();

    // Act
    host.repository.rings.add([]);
    await tester.pumpAndSettle();

    // Assert
    expect(find.byKey(const Key('incoming-call')), findsNothing);
  });
}

void _ringtoneTests() {
  testWidgets('aRing_ringsALoopedRingtone_untilItStops', (tester) async {
    // Arrange
    final host = await _pumpHost(tester);

    // Act
    host.repository.rings.add([_ring]);
    await tester.pump();

    // Assert
    expect(host.players.single.appliesSessionAttributes, isFalse);
    expect(host.players.single.calls, [
      'attributes ${AndroidAudioUsage.notificationRingtone}',
      'loop ${LoopMode.one}',
      'source asset:///${IncomingCallHost.ringAsset}',
      'play',
    ]);

    // Act
    host.repository.rings.add([]);
    await tester.pumpAndSettle();

    // Assert
    expect(host.players.single.calls.last, 'dispose');
  });

  testWidgets('aRingDuringAnotherCall_showsWithoutSound', (tester) async {
    // Arrange
    final host = await _pumpHost(tester);
    host.repository.othersInCall = true;
    final container = ProviderScope.containerOf(
      tester.element(find.text('chats')),
    );
    container
        .read(loginHomeserverSummaryProvider.notifier)
        .set(
          summaryWithFoci([
            {'type': 'livekit', 'livekit_service_url': 'https://rtc.test/'},
          ]),
        );
    unawaited(
      container
          .read(callControllerProvider.notifier)
          .join('!other:hs.test', isVideo: false),
    );
    await tester.pump();

    // Act
    host.repository.rings.add([_ring]);
    await tester.pumpAndSettle();

    // Assert
    expect(find.byKey(const Key('incoming-call')), findsOneWidget);
    expect(host.players, isEmpty);
  });
}

class _LockedApp {
  final repository = FakeCallRepository();
  final appKey = GlobalKey<NavigatorState>();
  final callsKey = GlobalKey<NavigatorState>();
  final back = RootBackButtonDispatcher();
  final callsBuilt = NavigatorBuiltObserver();
  final appBacks = <Object>[];
  var taps = 0;
}

Future<_LockedApp> _pumpLockableApp(
  WidgetTester tester, {
  required bool isLocked,
}) async {
  final app = _LockedApp();
  // As the router of the app does.
  app.back.addCallback(() async {
    app.appBacks.add('back');
    return true;
  });
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        callRepositoryProvider.overrideWithValue(app.repository),
        activeMatrixClientProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        navigatorKey: app.appKey,
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        builder: (context, child) => IncomingCallHost(
          navigatorKey: app.appKey,
          callNavigatorKey: app.callsKey,
          callObservers: [app.callsBuilt],
          backButtonDispatcher: app.back,
          createPlayer: ({androidApplyAudioAttributes = true}) =>
              _FakePlayer(appliesSessionAttributes: false),
          child: TwakeAppLock(
            dispatcher: app.back,
            initiallyEnabled: isLocked,
            child: child!,
          ),
        ),
        home: Scaffold(
          body: TextButton(
            onPressed: () => app.taps++,
            child: const Text('chats'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

Future<void> _openRingScreen(WidgetTester tester, _LockedApp app) async {
  IncomingCallScreen.open(app.callsKey.currentState!, _ring).ignore();
  await tester.pumpAndSettle();
}

final _ringScreen = find.byKey(const Key('incoming-call-screen'));

void _appLockTests() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(GetIt.instance.reset);

  testWidgets('theCallNavigator_isBuiltWhileTheAppIsLocked', (tester) async {
    // Act
    final app = await _pumpLockableApp(tester, isLocked: true);

    // Assert
    expect(await app.callsBuilt.built, same(app.callsKey.currentState));
    expect(find.byType(LockScreen), findsOneWidget);
  });

  testWidgets('aRingScreen_showsAboveTheLockedApp', (tester) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: true);
    expect(find.byType(LockScreen), findsOneWidget);

    // Act
    await _openRingScreen(tester, app);

    // Assert
    expect(_ringScreen.hitTestable(), findsOneWidget);
    expect(find.byType(LockScreen), findsOneWidget);
  });

  testWidgets('declineAboveTheLock_sendsItAndLeavesTheLockScreen', (
    tester,
  ) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: true);
    await _openRingScreen(tester, app);

    // Act
    await tester.tap(find.byKey(const Key('decline-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(_ringScreen, findsNothing);
    expect(find.byType(LockScreen).hitTestable(), findsOneWidget);
    expect(app.repository.calls, contains(r'decline $ring'));
  });

  testWidgets('aRingScreen_takesTheFocusFromTheLockScreen', (tester) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: true);
    final pin = FocusManager.instance.primaryFocus;
    expect(
      pin?.context?.findAncestorWidgetOfExactType<LockScreen>(),
      isNotNull,
    );

    // Act
    await _openRingScreen(tester, app);

    // Assert
    expect(FocusManager.instance.primaryFocus, isNot(pin));
  });

  testWidgets('aRingThatEnds_givesTheFocusBackToTheLockScreen', (tester) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: true);
    final pin = FocusManager.instance.primaryFocus;
    await _openRingScreen(tester, app);

    // Act
    await tester.tap(find.byKey(const Key('decline-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(FocusManager.instance.primaryFocus, pin);
  });

  testWidgets('noCall_letsTouchesReachTheApp', (tester) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: false);

    // Act
    await tester.tap(find.text('chats'));

    // Assert
    expect(app.taps, 1);
  });

  testWidgets('backWhileARingShows_staysOnTheRing', (tester) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: false);
    await _openRingScreen(tester, app);

    // Act
    final isHandled = await app.back.invokeCallback(Future.value(false));
    await tester.pumpAndSettle();

    // Assert
    expect(isHandled, isTrue);
    expect(_ringScreen, findsOneWidget);
    expect(app.appBacks, isEmpty);
  });

  testWidgets('answerOnTheBanner_opensTheCallOnTheCallNavigator', (
    tester,
  ) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: false);
    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();

    // Act
    await tester.tap(find.byKey(const Key('answer-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(
      find.descendant(
        of: find.byWidget(app.callsKey.currentWidget!),
        matching: find.byType(CallScreen),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('incoming-call')), findsNothing);

    // The call screen leaves its call on dispose, while the scope is alive.
    app.callsKey.currentState!.pop();
    await tester.pumpAndSettle();
  });

  testWidgets('aSecondRingOpeningAsTheFirstGoes_staysOverTheLock', (
    tester,
  ) async {
    // Arrange
    final shown = <Object?>[];
    var reply = Completer<void>()..complete();
    AndroidCallScreen.canShowOverLock = true;
    addTearDown(() => AndroidCallScreen.canShowOverLock = false);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('app.twake.android.chat/call_screen'),
      (call) async {
        if (call.method == 'showWhenLocked') shown.add(call.arguments);
        await reply.future;
        return null;
      },
    );
    final app = await _pumpLockableApp(tester, isLocked: true);
    await _openRingScreen(tester, app);
    final first = ModalRoute.of(tester.element(_ringScreen))!;
    final second = CallRing(
      eventId: r'$second',
      room: const CallRoom('!other:hs.test'),
      senderId: '@bob:hs.test',
      isVideo: false,
      expiresAt: DateTime(2100),
      roomName: 'Bob',
      isDirect: true,
    );

    // Act
    reply = Completer<void>();
    IncomingCallScreen.open(app.callsKey.currentState!, second).ignore();
    app.callsKey.currentState!.removeRoute(first);
    await tester.pump();
    reply.complete();
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Bob'), findsOneWidget);
    expect(shown, isNot(contains(false)));

    // Act
    await tester.tap(find.byKey(const Key('decline-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(shown.last, false);
  });

  testWidgets('answerAboveTheLock_opensTheCallWithoutThePin', (tester) async {
    // Arrange
    final app = await _pumpLockableApp(tester, isLocked: true);
    await _openRingScreen(tester, app);

    // Act
    await tester.tap(find.byKey(const Key('answer-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(CallScreen).hitTestable(), findsOneWidget);
    expect(find.byType(LockScreen), findsOneWidget);

    // Act
    app.callsKey.currentState!.pop();
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(CallScreen), findsNothing);
    expect(find.byType(LockScreen).hitTestable(), findsOneWidget);
  });
}
