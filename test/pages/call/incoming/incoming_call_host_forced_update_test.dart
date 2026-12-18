import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/data/app_update/forced_store_update.provider.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/app_update/entities/store_update.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_host.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_screen.dart';
import 'package:twake_chat/pages/call/mini/mini_call_host.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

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

final _banner = find.byKey(const Key('incoming-call'));
final _ringScreen = find.byKey(const Key('incoming-call-screen'));

class _App {
  final repository = FakeCallRepository();
  final appKey = GlobalKey<NavigatorState>();
  final callsKey = GlobalKey<NavigatorState>();
  final back = RootBackButtonDispatcher();
  late final ProviderContainer container;

  /// What the store check gives: set it, then [checkAgain].
  StoreUpdate? forced;

  /// When set, the store check waits for it.
  Completer<StoreUpdate?>? check;

  Future<void> checkAgain(WidgetTester tester) async {
    container.invalidate(forcedStoreUpdateProvider);
    await tester.pump();
    await tester.pump();
  }
}

Future<_App> _pumpApp(
  WidgetTester tester, {
  required bool isForced,
  bool isCheckPending = false,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (_) async => null,
  );
  final app = _App();
  if (isCheckPending) app.check = Completer<StoreUpdate?>();
  // As the router of the app does.
  app.back.addCallback(() async => true);
  if (isForced) {
    app.forced = StoreUpdate(version: '3.1.0', openStore: () async {});
  }
  app.container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      callRepositoryProvider.overrideWithValue(app.repository),
      activeMatrixClientProvider.overrideWithValue(null),
      forcedStoreUpdateProvider.overrideWith(
        (ref) async => app.check != null ? app.check!.future : app.forced,
      ),
    ],
  );
  app.container
      .read(loginHomeserverSummaryProvider.notifier)
      .set(
        summaryWithFoci([
          {'type': 'livekit', 'livekit_service_url': 'https://rtc.test/'},
        ]),
      );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: app.container,
      child: MaterialApp(
        navigatorKey: app.appKey,
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        // As the app does: the band of a minimized call above the host.
        builder: (context, child) => MiniCallHost(
          navigatorKey: app.callsKey,
          appNavigatorKey: app.appKey,
          child: IncomingCallHost(
            navigatorKey: app.appKey,
            callNavigatorKey: app.callsKey,
            backButtonDispatcher: app.back,
            child: child!,
          ),
        ),
        home: const Scaffold(body: Text('the update gate or the app')),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return app;
}

void _expectConnected(_App app) => expect(
  app.container.read(callControllerProvider),
  isA<CallConnected>(),
  reason: 'a call really joined',
);

void _ringTests() {
  testWidgets('notForced_aRing_showsItsBanner', (tester) async {
    final app = await _pumpApp(tester, isForced: false);

    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();

    expect(_banner, findsOneWidget);
  });

  testWidgets('forced_aRing_showsNoBannerOverTheGate', (tester) async {
    final app = await _pumpApp(tester, isForced: true);

    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();

    expect(_banner, findsNothing);
  });

  testWidgets('forced_theRingScreenOfThePush_isNotShownOverTheGate', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: true);

    final navigator = app.callsKey.currentState;
    if (navigator != null) IncomingCallScreen.open(navigator, _ring).ignore();
    await tester.pumpAndSettle();

    expect(_ringScreen, findsNothing);
  });

  testWidgets('theUpdateBecomingForced_hidesABannerThatRings', (tester) async {
    final app = await _pumpApp(tester, isForced: false);
    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();
    expect(_banner, findsOneWidget);

    app.forced = StoreUpdate(version: '3.1.0', openStore: () async {});
    await app.checkAgain(tester);

    expect(_banner, findsNothing);
  });
}

void _callInProgressTests() {
  testWidgets('theUpdateBecomingForced_doesNotCutTheCallInProgress', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: false);
    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-call')));
    await tester.pumpAndSettle();
    final call = find.byType(CallScreen, skipOffstage: false);
    expect(call, findsOneWidget);
    _expectConnected(app);

    app.forced = StoreUpdate(version: '3.1.0', openStore: () async {});
    await app.checkAgain(tester);
    await tester.pumpAndSettle();

    // Still mounted, so still in the call: leaving is what dispose does.
    expect(call, findsOneWidget);
    _expectConnected(app);
    expect(app.repository.calls.where((c) => c.startsWith('leave')), isEmpty);

    // The call screen leaves its call on dispose, while the scope is alive.
    app.callsKey.currentState!.pop();
    await tester.pumpAndSettle();
  });

  testWidgets('theUpdateBecomingForced_keepsTheCallScreenVisibleToHangUp', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: false);
    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-call')));
    await tester.pumpAndSettle();
    expect(find.byType(CallScreen), findsOneWidget);
    _expectConnected(app);

    app.forced = StoreUpdate(version: '3.1.0', openStore: () async {});
    await app.checkAgain(tester);
    await tester.pumpAndSettle();

    // On stage (not offstage): the user sees it and can hang up.
    expect(find.byType(CallScreen), findsOneWidget);
    _expectConnected(app);
    expect(app.repository.calls.where((c) => c.startsWith('leave')), isEmpty);

    app.callsKey.currentState!.pop();
    await tester.pumpAndSettle();
  });
}

void _answerRaceTests() {
  testWidgets('forcedBeforeTheHostRebuilt_aTapOnAnswer_answersNothing', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: false);
    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();
    expect(_banner, findsOneWidget);

    // The check says forced; no frame has drawn it yet: the banner is there.
    app.forced = StoreUpdate(version: '3.1.0', openStore: () async {});
    app.container.invalidate(forcedStoreUpdateProvider);
    await app.container.read(forcedStoreUpdateProvider.future);
    await tester.tap(find.byKey(const Key('answer-call')));
    await tester.pumpAndSettle();

    expect(find.byType(CallScreen, skipOffstage: false), findsNothing);
    expect(app.repository.calls.where((c) => c.startsWith('join')), isEmpty);
    // The ring was not used up: it shows again once the update is not forced.
    app.forced = null;
    await app.checkAgain(tester);
    expect(_banner, findsOneWidget);
  });

  testWidgets('aCallAnsweredWhileTheCheckRuns_staysVisibleWhenItEndsForced', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: false, isCheckPending: true);
    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-call')));

    // The check ends as forced before the frame of the call opening.
    app.check!.complete(StoreUpdate(version: '3.1.0', openStore: () async {}));
    await app.container.read(forcedStoreUpdateProvider.future);
    await tester.pumpAndSettle();

    expect(find.byType(CallScreen), findsOneWidget, reason: 'to hang up');
    _expectConnected(app);

    app.callsKey.currentState!.pop();
    await tester.pumpAndSettle();
  });
}

void _afterTheCallTests() {
  testWidgets('forced_afterTheCallEnded_aNewRingShowsNothing', (tester) async {
    final app = await _pumpApp(tester, isForced: false);
    app.repository.rings.add([_ring]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-call')));
    await tester.pumpAndSettle();
    app.forced = StoreUpdate(version: '3.1.0', openStore: () async {});
    await app.checkAgain(tester);
    await tester.pumpAndSettle();

    app.callsKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byType(CallScreen), findsNothing);

    final next = CallRing(
      eventId: r'$ring2',
      room: const CallRoom('!other:hs.test'),
      senderId: '@bob:hs.test',
      isVideo: false,
      expiresAt: DateTime(2100),
      roomName: 'Bob',
      isDirect: true,
    );
    app.repository.rings.add([next]);
    await tester.pumpAndSettle();
    final navigator = app.callsKey.currentState;
    if (navigator != null) IncomingCallScreen.open(navigator, next).ignore();
    await tester.pumpAndSettle();

    expect(_banner, findsNothing);
    expect(_ringScreen, findsNothing);
  });

  testWidgets('theUpdateStoppingBeingForced_showsTheRingScreenKeptHidden', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: true);
    final navigator = app.callsKey.currentState;
    if (navigator != null) IncomingCallScreen.open(navigator, _ring).ignore();
    await tester.pumpAndSettle();
    expect(_ringScreen, findsNothing);

    app.forced = null;
    await app.checkAgain(tester);
    await tester.pumpAndSettle();

    expect(_ringScreen, findsOneWidget);
  });
}

final _band = find.byKey(const Key('mini-call'));
final _anyCallScreen = find.byType(CallScreen, skipOffstage: false);

/// A call answered from its banner, then minimized to the band.
Future<_App> _pumpMinimizedCall(WidgetTester tester) async {
  final app = await _pumpApp(tester, isForced: false);
  app.repository.rings.add([_ring]);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('answer-call')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('call-minimize')));
  await tester.pumpAndSettle();
  return app;
}

Future<void> _forceTheUpdate(WidgetTester tester, _App app) async {
  app.forced = StoreUpdate(version: '3.1.0', openStore: () async {});
  await app.checkAgain(tester);
  await tester.pumpAndSettle();
}

void _minimizedCallTests() {
  testWidgets('forced_aMinimizedCallOpenedFromItsBand_isVisibleToHangUp', (
    tester,
  ) async {
    final app = await _pumpMinimizedCall(tester);
    expect(_band, findsOneWidget);
    await _forceTheUpdate(tester, app);
    expect(_band, findsOneWidget, reason: 'the band shows over the gate');

    await tester.tap(_band);
    await tester.pumpAndSettle();

    expect(find.byType(CallScreen), findsOneWidget, reason: 'not Offstage');
    expect(_band, findsNothing);
    _expectConnected(app);

    app.callsKey.currentState!.pop();
    await tester.pumpAndSettle();
  });

  testWidgets('forced_aCallMinimizedAgain_leavesTheGateAndTheBand', (
    tester,
  ) async {
    final app = await _pumpMinimizedCall(tester);
    await _forceTheUpdate(tester, app);
    await tester.tap(_band);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('call-minimize')));
    await tester.pumpAndSettle();

    expect(find.byType(CallScreen), findsNothing);
    expect(_band, findsOneWidget);
    _expectConnected(app);
  });

  testWidgets('forced_aRingWhileTheCallIsMinimized_showsNothingOverTheGate', (
    tester,
  ) async {
    final app = await _pumpMinimizedCall(tester);
    final next = CallRing(
      eventId: r'$ring2',
      room: const CallRoom('!other:hs.test'),
      senderId: '@bob:hs.test',
      isVideo: false,
      expiresAt: DateTime(2100),
      roomName: 'Bob',
      isDirect: true,
    );
    app.repository.rings.add([next]);
    await tester.pumpAndSettle();
    expect(_banner, findsOneWidget, reason: 'it shows before the gate');

    await _forceTheUpdate(tester, app);

    expect(_banner, findsNothing);
    expect(_ringScreen, findsNothing);
    expect(_anyCallScreen, findsNothing);
    _expectConnected(app);
  });
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(GetIt.instance.reset);
  _ringTests();
  _callInProgressTests();
  _answerRaceTests();
  _afterTheCallTests();
  _minimizedCallTests();
}
