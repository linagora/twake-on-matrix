import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_participant.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/call_video.dart';
import 'package:twake_chat/pages/call/mini/mini_call_controller.dart';
import 'package:twake_chat/pages/call/mini/mini_call_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../domain/call/fake_call_repository.dart';
import 'call_controller_test.dart' show summaryWithFoci;

const _roomId = '!room:hs.test';

void main() {
  late FakeCallRepository repository;
  late ProviderContainer container;

  setUp(() {
    GetIt.instance.registerSingleton(ResponsiveUtils());
    repository = FakeCallRepository();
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

  Future<void> pumpScreen(WidgetTester tester, {bool? ring}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => CallScreen.open(
                context,
                roomId: _roomId,
                title: 'Team',
                ring: ring,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> join(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('call-start')));
    await tester.pump();
    repository.participants.add([
      participant('@bob:hs.test:BOB', isLocal: true),
      participant(
        '@alice:hs.test:ALICE',
      ).copyWith(isMicrophoneOn: false, displayName: 'Alice'),
    ]);
    await tester.pump();
  }

  // The fake repository lives outside the fake zone of the test.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  }

  testWidgets('build_beforeTheCall_offersToStartIt', (tester) async {
    // Act
    await pumpScreen(tester);

    // Assert
    expect(find.text('Team'), findsOneWidget);
    expect(
      find.text('The call starts with your microphone on and your camera off.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('call-start')), findsOneWidget);
    expect(repository.calls, isEmpty);
  });

  testWidgets('build_whenACallRunsInTheRoom_showsWhoIsInItAndOffersToJoin', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    repository.people.add(const [
      CallPerson(userId: '@alice:hs.test', displayName: 'Alice'),
      CallPerson(userId: '@carol:hs.test', displayName: 'Carol'),
    ]);
    await settle(tester);

    // Assert
    expect(find.text('A call is going on, 2 people in it'), findsOneWidget);
    expect(find.byKey(const Key('call-people')), findsOneWidget);
    expect(find.text('Join the call (2 people)'), findsOneWidget);
    expect(find.byKey(const Key('call-start')), findsNothing);
  });

  testWidgets('join_whenACallRunsInTheRoom_joinsItWithoutVideo', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);
    repository.people.add(const [
      CallPerson(userId: '@alice:hs.test', displayName: 'Alice'),
    ]);
    await settle(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-join')));
    await tester.pump();

    // Assert
    expect(repository.calls, contains('join $_roomId video=false'));
  });

  testWidgets('startCall_always_joinsTheRoomWithoutVideo', (tester) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await join(tester);

    // Assert
    expect(repository.calls, contains('join $_roomId video=false'));
  });

  testWidgets('startCall_always_ringsTheOthers', (tester) async {
    await pumpScreen(tester);

    await join(tester);
    await settle(tester);

    expect(repository.calls, contains(startsWith('ring $_roomId')));
    expect(repository.calls, isNot(contains(startsWith('started'))));
  });

  testWidgets('startCall_withoutRinging_saysSoAndRingsNobody', (tester) async {
    await pumpScreen(tester, ring: false);

    expect(find.text('Start without ringing'), findsOneWidget);
    await join(tester);
    await settle(tester);

    expect(repository.calls, contains(startsWith('started $_roomId')));
    expect(repository.calls, isNot(contains(startsWith('ring'))));
  });

  testWidgets('retry_afterReopeningACallWithoutRinging_stillRingsNobody', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester, ring: false);
    await join(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    unawaited(
      CallScreen.open(
        tester.element(find.text('open')),
        roomId: _roomId,
        title: 'Team',
      ),
    );
    await settle(tester);
    repository.participants.addError(const CallConnectionFailedException());
    await settle(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-retry')));
    await settle(tester);

    // Assert
    expect(
      repository.calls.where((call) => call.startsWith('started $_roomId')),
      hasLength(2),
    );
    expect(repository.calls, isNot(contains(startsWith('ring'))));
  });

  testWidgets('retry_afterClosingTheLobbyOfAnotherRoom_stillRingsNobody', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester, ring: false);
    await join(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    unawaited(
      CallScreen.open(
        tester.element(find.text('open')),
        roomId: '!other:hs.test',
        title: 'Other',
      ),
    );
    await settle(tester);
    await tester.tap(find.byType(CloseButton));
    await settle(tester);
    unawaited(
      CallScreen.open(
        tester.element(find.text('open')),
        roomId: _roomId,
        title: 'Team',
      ),
    );
    await settle(tester);
    repository.participants.addError(const CallConnectionFailedException());
    await settle(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-retry')));
    await settle(tester);

    // Assert
    expect(repository.calls, isNot(contains(startsWith('ring'))));
  });

  testWidgets('tap_afterClosingAFailedCallWithoutRinging_ringsAgain', (
    tester,
  ) async {
    // Arrange
    repository.fetchError = const CallTokenFailedException();
    await pumpScreen(tester, ring: false);
    await tester.tap(find.byKey(const Key('call-start')));
    await settle(tester);
    await tester.tap(find.byType(CloseButton));
    await settle(tester);
    repository.fetchError = null;
    unawaited(
      CallScreen.open(
        tester.element(find.text('open')),
        roomId: _roomId,
        title: 'Team',
      ),
    );
    await settle(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-retry')));
    await settle(tester);

    // Assert
    expect(repository.calls, contains(startsWith('ring $_roomId')));
    expect(repository.calls, isNot(contains(startsWith('started'))));
  });

  testWidgets('answer_whileACancelledJoinOfTheRoomEnds_staysOpenAndJoins', (
    tester,
  ) async {
    // Arrange
    final gate = repository.joinGate = Completer<void>();
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('call-start')));
    await tester.pump();
    await tester.tap(find.byType(CloseButton));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(seconds: 1));
    final answered = container
        .read(callControllerProvider.notifier)
        .switchTo(_roomId, isVideo: false);
    await tester.pump();

    // Act
    gate.complete();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    await answered;

    // Assert
    expect(find.byType(CallScreen), findsOneWidget);
    expect(container.read(callControllerProvider), isA<CallConnected>());
    expect(
      repository.calls.where((call) => call == 'join $_roomId video=false'),
      hasLength(2),
    );
  });

  testWidgets('build_inTheCall_showsEachDeviceAndWhoIsMuted', (tester) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await join(tester);

    // Assert
    expect(find.text('You'), findsOneWidget);
    expect(find.text('Alice'), findsWidgets);
    expect(find.text('Microphone off'), findsOneWidget);
    expect(find.byIcon(Icons.mic), findsOneWidget);
  });

  testWidgets('microphone_inTheCall_turnsTheOwnMicrophoneOff', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-microphone')));
    await tester.pump();

    // Assert
    expect(repository.calls, contains('microphone false'));
  });

  testWidgets('leave_inTheCall_leavesAndClosesTheScreen', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-leave')));
    await settle(tester);

    // Assert
    expect(repository.calls, contains('leave $_roomId'));
    expect(find.byType(CallScreen), findsNothing);
  });

  testWidgets('back_inTheCall_minimizesTheCall', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    await tester.binding.handlePopRoute();
    await settle(tester);

    // Assert
    expect(repository.calls, isNot(contains('leave $_roomId')));
    expect(find.byType(CallScreen), findsNothing);
    expect(container.read(callControllerProvider), isA<CallConnected>());
    expect(
      container.read(miniCallControllerProvider),
      const MiniCallState.shown(roomId: _roomId, title: 'Team', peopleCount: 2),
    );
  });

  testWidgets('minimize_inTheCall_closesTheScreenAndKeepsTheCall', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-minimize')));
    await settle(tester);

    // Assert
    expect(find.byType(CallScreen), findsNothing);
    expect(repository.calls, isNot(contains('leave $_roomId')));
    expect(container.read(miniCallControllerProvider), isA<MiniCallShown>());
  });

  testWidgets('build_beforeTheCall_offersCloseNotMinimize', (tester) async {
    // Act
    await pumpScreen(tester);

    // Assert
    expect(find.byType(CloseButton), findsOneWidget);
    expect(find.byKey(const Key('call-minimize')), findsNothing);
  });

  testWidgets('open_theRoomOfTheMinimizedCall_hidesTheBand', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);

    // Act
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.byKey(const Key('call-minimize')), findsOneWidget);
    expect(
      container.read(miniCallControllerProvider),
      const MiniCallState.hidden(),
    );
  });

  testWidgets('startCall_whileInACallOfAnotherRoom_leavesItFirst', (
    tester,
  ) async {
    // Arrange
    await tester.runAsync(
      () => container
          .read(callControllerProvider.notifier)
          .join('!other:hs.test', isVideo: false),
    );
    await pumpScreen(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-start')));
    await settle(tester);

    // Assert
    expect(repository.calls, contains('leave !other:hs.test'));
    expect(repository.calls, contains('join $_roomId video=false'));
  });

  testWidgets('build_whenTheTokenIsRefused_saysWhyAndOffersARetry', (
    tester,
  ) async {
    // Arrange
    repository.fetchError = const CallTokenFailedException();
    await pumpScreen(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-start')));
    await tester.pump();

    // Assert
    expect(
      find.text('The call server refused the call. Try again in a moment.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('call-retry')), findsOneWidget);
  });

  testWidgets('dispose_whenTheRouteIsRemovedWithoutAPop_minimizesTheCall', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const Text('shared')),
            (_) => false,
          ),
    );
    await settle(tester);

    // Assert
    expect(repository.calls, isNot(contains('leave $_roomId')));
    expect(container.read(miniCallControllerProvider), isA<MiniCallShown>());
  });

  testWidgets('build_whenTheCallOfAnotherRoomEnds_staysOpen', (tester) async {
    // Arrange
    await pumpScreen(tester);
    final calls = container.read(callControllerProvider.notifier);

    // Act
    await tester.runAsync(() => calls.join('!other:hs.test', isVideo: false));
    await tester.pump();
    await tester.runAsync(calls.leave);
    await settle(tester);

    // Assert
    expect(find.byType(CallScreen), findsOneWidget);
  });

  testWidgets('build_whenTheCallEndsUnderAnotherRoute_closesOnlyTheCall', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute<void>(builder: (_) => const Text('above'))),
    );
    await tester.pumpAndSettle();

    // Act
    await tester.runAsync(
      container.read(callControllerProvider.notifier).leave,
    );
    await settle(tester);

    // Assert
    expect(find.text('above'), findsOneWidget);
    expect(find.byType(CallScreen, skipOffstage: false), findsNothing);
    expect(find.text('open', skipOffstage: false), findsOneWidget);
  });

  testWidgets('microphone_whenTheDeviceRefuses_saysSo', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);
    repository.mediaError = const CallMediaFailedException();

    // Act
    await tester.tap(find.byKey(const Key('call-microphone')));
    await tester.pump();
    await tester.pump();

    // Assert
    expect(
      find.text('The microphone could not be changed. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('camera_inTheCall_turnsTheOwnCameraOn', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-camera')));
    await tester.pump();

    // Assert
    expect(repository.calls, contains('camera true'));
  });

  testWidgets('build_whenAParticipantShowsTheCamera_showsTheVideo', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    repository.participants.add([
      participant('@bob:hs.test:BOB', isLocal: true),
      participant(
        '@alice:hs.test:ALICE',
      ).copyWith(isCameraOn: true, video: const CallVideoTrack('alice camera')),
    ]);
    await settle(tester);

    // Assert
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CallVideo && widget.video.handle == 'alice camera',
      ),
      findsOneWidget,
    );
  });

  testWidgets('speaker_inTheCall_turnsTheSpeakerOn', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);

    // Act
    await tester.tap(find.byKey(const Key('call-speaker')));
    await tester.pump();

    // Assert
    expect(repository.calls, contains('speaker true forced=true'));
  });

  testWidgets('camera_whenTheDeviceRefuses_saysSo', (tester) async {
    // Arrange
    await pumpScreen(tester);
    await join(tester);
    repository.mediaError = const CallMediaFailedException();

    // Act
    await tester.tap(find.byKey(const Key('call-camera')));
    await tester.pump();
    await tester.pump();

    // Assert
    expect(
      find.text('The camera could not be changed. Try again.'),
      findsOneWidget,
    );
  });
}
