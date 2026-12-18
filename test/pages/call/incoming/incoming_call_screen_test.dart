import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_controller.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_screen.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';

import '../../../domain/call/fake_call_repository.dart';
import '../call_controller_test.dart' show summaryWithFoci;

CallRing _ring({Duration ringsFor = const Duration(minutes: 1)}) => CallRing(
  eventId: r'$ring',
  room: const CallRoom('!dm:hs.test'),
  senderId: '@alice:hs.test',
  isVideo: false,
  expiresAt: DateTime.now().add(ringsFor),
  callerName: 'Alice',
  roomName: 'Alice',
  isDirect: true,
);

const _notifications = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);

class _App {
  final repository = FakeCallRepository();
  final navigatorKey = GlobalKey<NavigatorState>();
  final cancelled = <Object?>[];
}

Future<_App> _pumpApp(WidgetTester tester) async {
  final app = _App();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    _notifications,
    (call) async {
      if (call.method == 'cancel') app.cancelled.add(call.arguments);
      return null;
    },
  );
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      callRepositoryProvider.overrideWithValue(app.repository),
      activeMatrixClientProvider.overrideWithValue(null),
    ],
  );
  container
      .read(loginHomeserverSummaryProvider.notifier)
      .set(
        summaryWithFoci([
          {'type': 'livekit', 'livekit_service_url': 'https://rtc.test/'},
        ]),
      );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: app.navigatorKey,
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const Scaffold(body: Text('chats')),
      ),
    ),
  );
  return app;
}

Future<void> _open(
  WidgetTester tester,
  _App app,
  CallRing ring, {
  bool answer = false,
}) async {
  IncomingCallScreen.open(
    app.navigatorKey.currentState!,
    ring,
    isAnswered: answer,
  ).ignore();
  await tester.pumpAndSettle();
}

void _answerFromNotification(WidgetTester tester, String ringId) =>
    ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    ).read(ringAnswerControllerProvider.notifier).answer(ringId);

final _screen = find.byKey(const Key('incoming-call-screen'));

void main() {
  group('opening', _openingTests);
  group('answer and decline', _answerAndDeclineTests);
  group('closing', _closingTests);
  group('answer from the notification', _answerFromNotificationTests);
}

void _openingTests() {
  testWidgets('open_showsWhoCalls', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);

    // Act
    await _open(tester, app, _ring());

    // Assert
    expect(_screen, findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('is calling you'), findsOneWidget);
  });

  testWidgets('back_doesNotLeaveTheRing', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring());

    // Act
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Assert
    expect(_screen, findsOneWidget);
  });
}

void _answerAndDeclineTests() {
  testWidgets('decline_sendsTheDeclineAndCloses', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring());

    // Act
    await tester.tap(find.byKey(const Key('decline-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(app.repository.calls, contains(r'decline $ring'));
    expect(_screen, findsNothing);
    expect(find.text('chats'), findsOneWidget);
    expect(app.cancelled, isNotEmpty);
  });

  testWidgets('answer_joinsAudioOnlyOnTheCallScreen', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring());

    // Act
    await tester.tap(find.byKey(const Key('answer-call')));
    await tester.pumpAndSettle();

    // Assert
    expect(app.repository.calls, contains('join !dm:hs.test video=false'));
    expect(_screen, findsNothing);
    expect(find.byType(CallScreen), findsOneWidget);
  });

  testWidgets('answeredFromTheNotification_joinsAtOnce', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);

    // Act
    await _open(tester, app, _ring(), answer: true);

    // Assert
    expect(app.repository.calls, contains('join !dm:hs.test video=false'));
    expect(find.byType(CallScreen), findsOneWidget);
  });
}

void _closingTests() {
  testWidgets('aRingThatLapses_closes', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring(ringsFor: const Duration(seconds: 2)));

    // Act
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Assert
    expect(_screen, findsNothing);
  });

  testWidgets('aRingThatStopsElsewhere_closes', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    final ring = _ring();
    await _open(tester, app, ring);
    app.repository.rings.add([ring]);
    await tester.pump();

    // Act: answered on another device, or the caller left.
    app.repository.rings.add([]);
    await tester.pumpAndSettle();

    // Assert
    expect(_screen, findsNothing);
  });

  testWidgets('aRingNotSyncedYet_staysOpen', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring());

    // Act
    app.repository.rings.add([]);
    await tester.pumpAndSettle();

    // Assert
    expect(_screen, findsOneWidget);
  });

  testWidgets('aRingSyncedBeforeTheScreen_closesWhenItStops', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    final ring = _ring();
    ProviderScope.containerOf(
      tester.element(find.text('chats')),
    ).listen(callRingsProvider, (_, _) {});
    await tester.pump();
    app.repository.rings.add([ring]);
    await tester.pump();
    await _open(tester, app, ring);

    // Act
    app.repository.rings.add([]);
    await tester.pumpAndSettle();

    // Assert
    expect(_screen, findsNothing);
  });

  testWidgets('aRingThatStops_closesItsOwnScreenOnly', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring(ringsFor: const Duration(seconds: 2)));
    await _open(
      tester,
      app,
      CallRing(
        eventId: r'$other',
        room: const CallRoom('!group:hs.test'),
        senderId: '@carol:hs.test',
        isVideo: false,
        expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        callerName: 'Carol',
        roomName: 'Team',
      ),
    );

    // Act: the first ring, under the second, lapses.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Assert
    expect(_screen, findsOneWidget);
    expect(find.text('Carol'), findsOneWidget);
  });
}

void _answerFromNotificationTests() {
  testWidgets('answerFromNotification_answersTheRingOnScreen', (tester) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring());

    // Act
    _answerFromNotification(tester, r'$ring');
    await tester.pumpAndSettle();

    // Assert
    expect(app.repository.calls, contains('join !dm:hs.test video=false'));
    expect(find.byType(CallScreen), findsOneWidget);
  });

  testWidgets('answerFromNotification_ofAnotherRing_doesNothing', (
    tester,
  ) async {
    // Arrange
    final app = await _pumpApp(tester);
    await _open(tester, app, _ring());

    // Act
    _answerFromNotification(tester, r'$other');
    await tester.pumpAndSettle();

    // Assert
    expect(_screen, findsOneWidget);
  });
}
