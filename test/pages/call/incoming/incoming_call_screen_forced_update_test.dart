import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/app_update/forced_store_update.provider.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/app_update/entities/store_update.dart';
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

final _ring = CallRing(
  eventId: r'$ring',
  room: const CallRoom('!dm:hs.test'),
  senderId: '@alice:hs.test',
  isVideo: false,
  expiresAt: DateTime.now().add(const Duration(minutes: 5)),
  callerName: 'Alice',
  roomName: 'Alice',
  isDirect: true,
);

final _screen = find.byKey(const Key('incoming-call-screen'));
final _call = find.byType(CallScreen, skipOffstage: false);

class _App {
  final repository = FakeCallRepository();
  final navigatorKey = GlobalKey<NavigatorState>();
  late final ProviderContainer container;
}

/// The update gate being up is what the app knows from the store check.
Future<_App> _pumpApp(WidgetTester tester, {required bool isForced}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (_) async => null,
  );
  final app = _App();
  app.container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      callRepositoryProvider.overrideWithValue(app.repository),
      activeMatrixClientProvider.overrideWithValue(null),
      forcedStoreUpdateProvider.overrideWith(
        (ref) async => isForced
            ? StoreUpdate(version: '3.1.0', openStore: () async {})
            : null,
      ),
    ],
  );
  // The gate of the app watches the check: it has answered by now.
  app.container.listen(forcedStoreUpdateProvider, (_, _) {});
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
        navigatorKey: app.navigatorKey,
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const Scaffold(body: Text('chats')),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return app;
}

void _expectNotJoined(_App app) {
  expect(
    app.repository.calls.where((c) => c.startsWith('join')),
    isEmpty,
    reason: 'no call joined behind the update gate',
  );
  expect(_call, findsNothing);
  expect(_screen, findsNothing, reason: 'the ring screen closes');
}

void main() {
  testWidgets('forced_aCallAnsweredFromItsNotification_isNotJoined', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: true);

    IncomingCallScreen.open(
      app.navigatorKey.currentState!,
      _ring,
      isAnswered: true,
    ).ignore();
    await tester.pumpAndSettle();

    _expectNotJoined(app);
  });

  testWidgets('forced_aNotificationAnswerOnAnOpenRingScreen_isNotJoined', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: true);
    IncomingCallScreen.open(app.navigatorKey.currentState!, _ring).ignore();
    await tester.pumpAndSettle();

    app.container.read(ringAnswerControllerProvider.notifier).answer(r'$ring');
    await tester.pumpAndSettle();

    _expectNotJoined(app);
  });

  testWidgets('notForced_aCallAnsweredFromItsNotification_isJoined', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: false);

    IncomingCallScreen.open(
      app.navigatorKey.currentState!,
      _ring,
      isAnswered: true,
    ).ignore();
    await tester.pumpAndSettle();

    expect(app.repository.calls, contains('join !dm:hs.test video=false'));
    expect(_call, findsOneWidget);
  });

  testWidgets('notForced_aNotificationAnswerOnAnOpenRingScreen_isJoined', (
    tester,
  ) async {
    final app = await _pumpApp(tester, isForced: false);
    IncomingCallScreen.open(app.navigatorKey.currentState!, _ring).ignore();
    await tester.pumpAndSettle();

    app.container.read(ringAnswerControllerProvider.notifier).answer(r'$ring');
    await tester.pumpAndSettle();

    expect(app.repository.calls, contains('join !dm:hs.test video=false'));
    expect(_call, findsOneWidget);
  });
}
