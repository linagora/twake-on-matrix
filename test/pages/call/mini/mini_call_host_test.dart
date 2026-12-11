import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app_lock/flutter_app_lock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/mini/mini_call_host.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/call/fake_call_repository.dart';
import '../call_controller_test.dart' show summaryWithFoci;

const _roomId = '!room:hs.test';
const _statusBar = 40.0;

void main() {
  late FakeCallRepository repository;
  late ProviderContainer container;
  late GlobalKey<NavigatorState> navigatorKey;

  setUp(() {
    GetIt.instance.registerSingleton(ResponsiveUtils());
    repository = FakeCallRepository();
    navigatorKey = GlobalKey<NavigatorState>();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        callRepositoryProvider.overrideWithValue(repository),
        activeMatrixClientProvider.overrideWithValue(null),
      ],
    );
    container
        .read(loginHomeserverSummaryProvider.notifier)
        .set(
          summaryWithFoci([
            {'type': 'livekit', 'livekit_service_url': 'https://rtc.test'},
          ]),
        );
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  }

  Future<void> pumpApp(WidgetTester tester, {bool appLock = false}) async {
    tester.view.padding = const FakeViewPadding(top: _statusBar * 3);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: navigatorKey,
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          // The counter sits outside the navigator, which a GlobalKey keeps.
          builder: (context, child) {
            final app = Column(
              children: [
                const _Counter(),
                Expanded(child: child!),
              ],
            );
            return MiniCallHost(
              navigatorKey: navigatorKey,
              appNavigatorKey: navigatorKey,
              child: appLock
                  ? AppLock(
                      builder: (_, _) => app,
                      lockScreenBuilder: (_) =>
                          const MaterialApp(home: Text('locked')),
                      initiallyEnabled: false,
                      initialBackgroundLockLatency: Duration.zero,
                    )
                  : app,
            );
          },
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  Text(
                    'top ${MediaQuery.paddingOf(context).top}',
                    key: const Key('chats'),
                  ),
                  TextButton(
                    onPressed: () => CallScreen.open(
                      context,
                      roomId: _roomId,
                      title: 'Team',
                    ),
                    child: const Text('open'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      CallScreen.route(context, roomId: _roomId, title: 'Team'),
                    ),
                    child: const Text('push route'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> minimizeACall(
    WidgetTester tester, {
    bool appLock = false,
  }) async {
    await pumpApp(tester, appLock: appLock);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('call-start')));
    await tester.pump();
    repository.participants.add([
      participant('@bob:hs.test:BOB', isLocal: true),
      participant('@alice:hs.test:ALICE'),
    ]);
    await tester.pump();
    await tester.tap(find.byKey(const Key('call-minimize')));
    await settle(tester);
  }

  testWidgets('build_withoutAMinimizedCall_showsNoBand', (tester) async {
    // Act
    await pumpApp(tester);

    // Assert
    expect(find.byType(MiniCallBand), findsNothing);
    expect(find.text('top $_statusBar'), findsOneWidget);
  });

  testWidgets('build_whenTheCallIsMinimized_showsTheBandAboveTheApp', (
    tester,
  ) async {
    // Act
    await minimizeACall(tester);

    // Assert
    expect(find.byType(MiniCallBand), findsOneWidget);
    expect(find.text('Team'), findsOneWidget);
    expect(find.text('2 people in the call'), findsOneWidget);
    expect(find.text('top 0.0'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('chats'))).dy,
      greaterThan(tester.getBottomLeft(find.byType(MiniCallBand)).dy - 1),
    );
  });

  testWidgets('build_aboveTheNavigator_stylesItsTextsAsMaterial', (
    tester,
  ) async {
    // Act
    await minimizeACall(tester);

    // Assert
    final count = tester.element(find.text('2 people in the call'));
    expect(
      DefaultTextStyle.of(count).style.decorationStyle,
      isNot(TextDecorationStyle.double),
    );
  });

  testWidgets('tap_onTheBand_bringsTheCallScreenBack', (tester) async {
    // Arrange
    await minimizeACall(tester);

    // Act
    await tester.tap(find.byKey(const Key('mini-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.byKey(const Key('call-minimize')), findsOneWidget);
    expect(find.byType(MiniCallBand), findsNothing);
  });

  testWidgets('route_pushedWithoutOpen_hidesTheBand', (tester) async {
    // Arrange
    await minimizeACall(tester);

    // Act
    await tester.tap(find.text('push route'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.byType(MiniCallBand), findsNothing);
  });

  testWidgets('band_whenItShowsAndHides_keepsTheStateOfTheApp', (tester) async {
    // Arrange
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('counter')));
    await tester.pump();

    // Act
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('call-start')));
    await tester.pump();
    repository.participants.add([
      participant('@bob:hs.test:BOB', isLocal: true),
    ]);
    await tester.pump();
    await tester.tap(find.byKey(const Key('call-minimize')));
    await settle(tester);
    final whileShown = find.byType(MiniCallBand).evaluate().length;
    await tester.tap(find.text('Hang up'));
    await settle(tester);

    // Assert
    expect(whileShown, 1);
    expect(find.byType(MiniCallBand), findsNothing);
    expect(find.text('taps 1'), findsOneWidget);
  });

  testWidgets('enter_onTheFocusedBand_bringsTheCallScreenBack', (tester) async {
    // Arrange
    await minimizeACall(tester);
    Focus.of(tester.element(find.byType(LinagoraAlert))).requestFocus();
    await tester.pump();

    // Act
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.byType(MiniCallBand), findsNothing);
  });

  testWidgets('hangUp_onTheBand_leavesTheCallAndHidesTheBand', (tester) async {
    // Arrange
    await minimizeACall(tester);

    // Act
    await tester.tap(find.text('Hang up'));
    await settle(tester);

    // Assert
    expect(repository.calls, contains('leave $_roomId'));
    expect(container.read(callControllerProvider), const CallState.idle());
    expect(find.byType(MiniCallBand), findsNothing);
    expect(find.byType(CallScreen), findsNothing);
  });

  testWidgets('build_whenPeopleJoin_countsThem', (tester) async {
    // Arrange
    await minimizeACall(tester);

    // Act
    repository.participants.add([
      participant('@bob:hs.test:BOB', isLocal: true),
      participant('@alice:hs.test:ALICE'),
      participant('@carol:hs.test:CAROL'),
    ]);
    await settle(tester);

    // Assert
    expect(find.text('3 people in the call'), findsOneWidget);
  });
  testWidgets('build_whenTheMinimizedCallFails_showsWhy', (tester) async {
    // Arrange
    await minimizeACall(tester);

    // Act
    repository.participants.addError(const CallConnectionFailedException());
    await settle(tester);

    // Assert
    expect(find.byType(MiniCallBand), findsNothing);
    expect(
      find.text(
        L10n.of(
          tester.element(find.byKey(const Key('chats'))),
        )!.callErrorConnectionFailed,
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'build_whenTheMinimizedCallFailsUnderTheAppLock_showsWhyOnUnlock',
    (tester) async {
      // Arrange
      await minimizeACall(tester, appLock: true);
      final lock = AppLock.of(tester.element(find.byKey(const Key('chats'))))!;
      unawaited(lock.showLockScreen());
      await settle(tester);
      final message = L10n.of(
        tester.element(find.byKey(const Key('chats'), skipOffstage: false)),
      )!.callErrorConnectionFailed;

      // Act
      repository.participants.addError(const CallConnectionFailedException());
      await settle(tester);
      await tester.pump(const Duration(seconds: 7));
      final whileLocked = find.text(message, skipOffstage: false);
      expect(whileLocked, findsNothing);
      lock.didUnlock();
      await settle(tester);

      // Assert
      expect(find.text(message), findsOneWidget);
    },
  );
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var _taps = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: const Key('counter'),
    onTap: () => setState(() => _taps++),
    child: Text('taps $_taps'),
  );
}
