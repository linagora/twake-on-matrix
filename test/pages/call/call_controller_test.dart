import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' hide CallState;
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';

import '../../domain/call/fake_call_repository.dart';

HomeserverSummary summaryWithFoci(List<Map<String, Object?>> foci) =>
    HomeserverSummary(
      discoveryInformation: DiscoveryInformation(
        mHomeserver: HomeserverInformation(
          baseUrl: Uri.parse('https://hs.test'),
        ),
        additionalProperties: {'org.matrix.msc4143.rtc_foci': foci},
      ),
      versions: GetVersionsResponse(versions: ['v1.11']),
      loginFlows: [],
    );

void main() {
  late FakeCallRepository repository;
  late ProviderContainer container;

  CallController controller() =>
      container.read(callControllerProvider.notifier);

  CallState state() => container.read(callControllerProvider);

  Future<void> leaveWhileJoining(Completer<void> gate) async {
    final joining = controller().join('!room', isVideo: false);
    await pumpEventQueue();
    await controller().leave();
    gate.complete();
    await joining;
  }

  void expectEndedAs<T extends CallException>() {
    expect((state() as CallFailed).error, isA<T>());
    expect(repository.calls, containsAllInOrder(['disconnect', 'leave !room']));
  }

  setUp(() {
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
            {
              'type': 'livekit',
              'livekit_service_url': 'https://rtc.test/',
              'livekit_base_url': 'https://meet.test',
            },
          ]),
        );
  });

  test('join_withATokenService_connectsThroughIt', () async {
    // Act
    await controller().join('!room', isVideo: false);

    // Assert
    expect(
      state(),
      const CallState.connected(roomId: '!room', isDirect: false),
    );
    expect(repository.calls, contains('fetchServer !room https://rtc.test'));
  });

  test('join_whileInProgress_isConnecting', () async {
    // Act
    final joining = controller().join('!room', isVideo: false);

    // Assert
    expect(state(), const CallState.connecting(roomId: '!room'));
    await joining;
  });

  test('switchTo_theRoomItIsJoining_keepsThatJoin', () async {
    // Arrange
    final gate = repository.joinGate = Completer<void>();
    final first = controller().switchTo('!room', isVideo: false);
    await pumpEventQueue();

    // Act
    final again = controller().switchTo('!room', isVideo: false);
    gate.complete();
    await Future.wait([first, again]);

    // Assert
    expect(state(), isA<CallConnected>());
    expect(repository.calls, isNot(contains('leave !room')));
    expect(
      repository.calls.where((call) => call == 'join !room video=false'),
      hasLength(1),
    );
  });

  test('switchTo_theRoomOfACancelledJoin_joinsItAgain', () async {
    // Arrange
    final gate = repository.joinGate = Completer<void>();
    final first = controller().join('!room', isVideo: false);
    await pumpEventQueue();
    await controller().leave();

    // Act
    final again = controller().switchTo('!room', isVideo: false);
    gate.complete();
    await Future.wait([first, again]);

    // Assert
    expect(state(), isA<CallConnected>());
    expect(
      repository.calls.where((call) => call == 'join !room video=false'),
      hasLength(2),
    );
  });

  test('leaveRoom_ofASwitchWaitingForACancelledJoin_dropsTheSwitch', () async {
    // Arrange
    final gate = repository.joinGate = Completer<void>();
    final first = controller().join('!x', isVideo: false);
    await pumpEventQueue();
    await controller().leave();
    final switching = controller().switchTo('!y', isVideo: false);
    await pumpEventQueue();

    // Act
    await controller().leaveRoom('!y');
    gate.complete();
    await Future.wait([first, switching]);

    // Assert
    expect(state(), isA<CallIdle>());
    expect(repository.calls, isNot(contains('join !y video=false')));
  });

  test('switchTo_aSecondTimeWhileTheFirstWaits_joinsOnlyTheLastRoom', () async {
    // Arrange
    final gate = repository.joinGate = Completer<void>();
    final first = controller().join('!x', isVideo: false);
    await pumpEventQueue();
    await controller().leave();
    final toY = controller().switchTo('!y', isVideo: false);
    await pumpEventQueue();

    // Act
    final toZ = controller().switchTo('!z', isVideo: false);
    gate.complete();
    await Future.wait([first, toY, toZ]);

    // Assert
    expect(
      state(),
      isA<CallConnected>().having((s) => s.roomId, 'roomId', '!z'),
    );
    expect(repository.calls, isNot(contains('join !y video=false')));
  });

  test('join_whenItFails_keepsTheTypedError', () async {
    // Arrange
    repository.fetchError = const CallTokenFailedException();

    // Act
    await controller().join('!room', isVideo: false);

    // Assert
    expect(
      state(),
      isA<CallFailed>().having(
        (s) => s.error,
        'error',
        isA<CallTokenFailedException>(),
      ),
    );
  });

  test('join_whenAProgrammerErrorEscapes_failsAndSurfacesIt', () async {
    // Arrange
    repository.staleError = StateError('database closed');

    // Act & Assert
    await expectLater(
      controller().join('!room', isVideo: false),
      throwsA(isA<StateError>()),
    );
    expect((state() as CallFailed).error, isA<CallConnectionFailedException>());
  });

  test('join_afterAProgrammerError_canJoinAgain', () async {
    // Arrange
    repository.staleError = StateError('database closed');
    await controller().join('!room', isVideo: false).catchError((_) {});
    repository.staleError = null;

    // Act
    await controller().join('!room', isVideo: false);

    // Assert
    expect(state(), isA<CallConnected>());
  });

  test('join_withoutATokenService_failsAsUnavailable', () async {
    // Arrange
    container.read(loginHomeserverSummaryProvider.notifier).set(null);

    // Act
    await controller().join('!room', isVideo: false);

    // Assert
    expect(
      (state() as CallFailed).error,
      isA<CallServiceUnavailableException>(),
    );
  });

  test('onParticipants_whileConnected_showsThem', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    final everyone = [
      participant('@me:hs.test:DEV', isLocal: true),
      participant('@bob:hs.test:BOB'),
    ];

    // Act
    repository.participants.add(everyone);
    await pumpEventQueue();

    // Assert
    expect((state() as CallConnected).participants, everyone);
  });

  test('join_whenAskedForVideoInAVoiceRoom_keepsTheEarpiece', () async {
    repository.roomInfo = const CallRoomInfo(
      isEncrypted: false,
      isDirect: false,
      canJoin: true,
      isVoiceRoom: true,
    );

    await controller().join('!voice', isVideo: true);

    expect((state() as CallConnected).isSpeakerOn, isFalse);
  });

  test('onParticipants_whenTheOtherLeavesADirectCall_leaves', () async {
    // Arrange
    repository.roomInfo = const CallRoomInfo(
      isEncrypted: false,
      isDirect: true,
      canJoin: true,
      isVoiceRoom: false,
    );
    await controller().join('!dm', isVideo: false);
    repository.participants.add([
      participant('@me:hs.test:DEV', isLocal: true),
      participant('@bob:hs.test:BOB'),
    ]);
    await pumpEventQueue();

    // Act
    repository.participants.add([
      participant('@me:hs.test:DEV', isLocal: true),
    ]);
    await pumpEventQueue();

    // Assert
    expect(state(), const CallState.idle());
    expect(
      repository.calls,
      containsAllInOrder(['disconnect', 'stopKeys', 'leave !dm']),
    );
  });

  test('onParticipants_whenLeftAloneInAGroupCall_staysConnected', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.participants.add([
      participant('@me:hs.test:DEV', isLocal: true),
      participant('@bob:hs.test:BOB'),
    ]);
    await pumpEventQueue();

    // Act
    repository.participants.add([
      participant('@me:hs.test:DEV', isLocal: true),
    ]);
    await pumpEventQueue();

    // Assert
    expect(state(), isA<CallConnected>());
  });

  group('declined', () {
    const direct = CallRoomInfo(
      isEncrypted: false,
      isDirect: true,
      canJoin: true,
      isVoiceRoom: false,
    );

    test('aDirectCallStillAlone_endsAsDeclined', () async {
      // Arrange
      repository.roomInfo = direct;
      await controller().join('!dm', isVideo: false);
      repository.participants.add([
        participant('@me:hs.test:DEV', isLocal: true),
      ]);
      await pumpEventQueue();

      // Act
      repository.declines.add(null);
      await pumpEventQueue();

      // Assert
      expect((state() as CallFailed).error, isA<CallDeclinedException>());
      expect(repository.calls, containsAllInOrder(['disconnect', 'leave !dm']));
    });

    test('aDirectCallTheOtherJoined_staysConnected', () async {
      // Arrange
      repository.roomInfo = direct;
      await controller().join('!dm', isVideo: false);
      repository.participants.add([
        participant('@me:hs.test:DEV', isLocal: true),
        participant('@bob:hs.test:BOB'),
      ]);
      await pumpEventQueue();

      // Act
      repository.declines.add(null);
      await pumpEventQueue();

      // Assert
      expect(state(), isA<CallConnected>());
    });

    test('aGroupCall_staysConnected', () async {
      // Arrange
      await controller().join('!room', isVideo: false);
      await pumpEventQueue();

      // Act
      repository.declines.add(null);
      await pumpEventQueue();

      // Assert
      expect(state(), isA<CallConnected>());
    });
  });

  test('leave_whenTheMembershipCannotBeEnded_goesIdle', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.leaveError = const CallMembershipFailedException();

    // Act
    await controller().leave();

    // Assert
    expect(state(), const CallState.idle());
    expect(repository.calls, containsAllInOrder(['disconnect', 'leave !room']));
  });

  test('setMicrophone_whenRefused_answersFalse', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.mediaError = const CallMediaFailedException();

    // Act
    final isOn = await controller().setMicrophone(isOn: true);

    // Assert
    expect(isOn, isFalse);
  });

  test('join_anAudioCall_startsOnTheEarpiece', () async {
    // Act
    await controller().join('!room', isVideo: false);

    // Assert
    expect((state() as CallConnected).isSpeakerOn, isFalse);
  });

  test('setCamera_beforeAnOutputIsPicked_turnsTheSpeakerOn', () async {
    // Arrange
    await controller().join('!room', isVideo: false);

    // Act
    final isChanged = await controller().setCamera(isOn: true);

    // Assert
    expect(isChanged, isTrue);
    expect((state() as CallConnected).isSpeakerOn, isTrue);
    expect(
      repository.calls,
      containsAllInOrder(['camera true', 'speaker true forced=false']),
    );
  });

  test('setCamera_afterTheEarpieceIsPicked_keepsIt', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    await controller().setSpeaker(isOn: true);
    await controller().setSpeaker(isOn: false);
    repository.calls.clear();

    // Act
    await controller().setCamera(isOn: true);

    // Assert
    expect(repository.calls, ['camera true']);
    expect((state() as CallConnected).isSpeakerOn, isFalse);
  });

  test('setCamera_whenRefused_answersFalseAndKeepsTheOutput', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.mediaError = const CallMediaFailedException();

    // Act
    final isChanged = await controller().setCamera(isOn: true);

    // Assert
    expect(isChanged, isFalse);
    expect((state() as CallConnected).isSpeakerOn, isFalse);
  });

  test('setSpeaker_inTheCall_forcesItOverAHeadset', () async {
    // Arrange
    await controller().join('!room', isVideo: false);

    // Act
    await controller().setSpeaker(isOn: true);

    // Assert
    expect((state() as CallConnected).isSpeakerOn, isTrue);
    expect(repository.calls.last, 'speaker true forced=true');
  });

  test('setCamera_finishingInALaterCall_leavesItsSpeaker', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.cameraGate = Completer<void>();
    final camera = controller().setCamera(isOn: true);
    await pumpEventQueue();
    await controller().leave();
    await controller().join('!other', isVideo: false);

    // Act
    repository.cameraGate!.complete();
    await camera;

    // Assert
    expect(repository.calls, isNot(contains('speaker true forced=false')));
    expect((state() as CallConnected).isSpeakerOn, isFalse);
  });

  test('setSpeaker_whileTheCameraSwitchesIt_keepsTheExplicitChoice', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.speakerGate = Completer<void>();
    final camera = controller().setCamera(isOn: true);
    await pumpEventQueue();
    repository.speakerGate = null;
    await controller().setSpeaker(isOn: false);

    // Act
    repository.speakerGateOf.first.complete();
    await camera;

    // Assert
    expect((state() as CallConnected).isSpeakerOn, isFalse);
    expect((state() as CallConnected).isSpeakerChosen, isTrue);
  });

  test('setSpeaker_outsideACall_changesNothing', () async {
    // Act
    await controller().setSpeaker(isOn: true);

    // Assert
    expect(repository.calls, isEmpty);
  });

  test('leave_beforeTheMediaConnects_connectsNoMedia', () async {
    // Arrange
    final joining = controller().join('!room', isVideo: false);

    // Act
    await controller().leave();
    await joining;

    // Assert
    expect(state(), const CallState.idle());
    expect(repository.calls, isNot(contains(startsWith('connect'))));
  });

  test('leave_whileTheMembershipIsSent_leavesOnceJoined', () async {
    // Arrange
    final gate = repository.joinGate = Completer<void>();

    // Act
    await leaveWhileJoining(gate);

    // Assert
    expect(state(), const CallState.idle());
    expect(
      repository.calls,
      containsAllInOrder(['join !room video=false', 'leave !room']),
    );
  });

  test(
    'onParticipants_whenTheOtherLeavesADirectCallWithMyTwoDevices_leaves',
    () async {
      // Arrange
      repository.roomInfo = const CallRoomInfo(
        isEncrypted: false,
        isDirect: true,
        canJoin: true,
        isVoiceRoom: false,
      );
      await controller().join('!dm', isVideo: false);
      repository.participants.add([
        participant('@me:hs.test:DEV', isLocal: true),
        participant('@me:hs.test:TABLET'),
        participant('@bob:hs.test:BOB'),
      ]);
      await pumpEventQueue();

      // Act
      repository.participants.add([
        participant('@me:hs.test:DEV', isLocal: true),
        participant('@me:hs.test:TABLET'),
      ]);
      await pumpEventQueue();

      // Assert
      expect(state(), const CallState.idle());
    },
  );

  test('leave_whileTheMediaConnects_sendsNoMembership', () async {
    // Arrange
    final gate = repository.connectGate = Completer<void>();

    // Act
    await leaveWhileJoining(gate);

    // Assert
    expect(state(), const CallState.idle());
    expect(repository.calls.last, 'disconnect');
    expect(repository.calls, isNot(contains('join !room video=false')));
  });

  test('join_whileThePreviousCallLeaves_waitsForItsCleanup', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.leaveGate = Completer<void>();
    final leaving = controller().leave();

    // Act
    final joining = controller().join('!other', isVideo: false);
    await pumpEventQueue();
    final callsBeforeTheLeave = [...repository.calls];
    repository.leaveGate!.complete();
    await leaving;
    await joining;

    // Assert
    expect(callsBeforeTheLeave, isNot(contains('endStale !other')));
    expect(
      repository.calls,
      containsAllInOrder([
        'leave !room',
        'endStale !other',
        'join !other video=false',
      ]),
    );
  });

  test('onParticipants_whenTheMediaIsLost_failsAndEndsTheCall', () async {
    // Arrange
    await controller().join('!room', isVideo: false);

    // Act
    repository.participants.addError(const CallConnectionFailedException());
    await pumpEventQueue();

    // Assert
    expectEndedAs<CallConnectionFailedException>();
  });

  test('join_whenThePreviousLeaveNeverEnds_joinsAfterAWhile', () {
    fakeAsync((async) {
      // Arrange
      controller().join('!room', isVideo: false);
      async.flushMicrotasks();
      repository.leaveGate = Completer<void>();
      controller().leave();
      async.flushMicrotasks();

      // Act
      controller().join('!other', isVideo: false);
      async.elapse(const Duration(seconds: 5));
      final callsAfterFiveSeconds = [...repository.calls];
      async.elapse(const Duration(seconds: 6));

      // Assert
      expect(callsAfterFiveSeconds, isNot(contains('endStale !other')));
      expect(repository.calls, contains('join !other video=false'));
      expect(state(), isA<CallConnected>());
    });
  });

  test('onRoomEncrypted_duringTheCall_endsIt', () async {
    // Arrange
    await controller().join('!room', isVideo: false);

    // Act
    repository.encryptions.add(null);
    await pumpEventQueue();

    // Assert
    expectEndedAs<CallEncryptionTurnedOnException>();
  });

  test('onRoomEncrypted_inAnEncryptedRoom_staysConnected', () async {
    // Arrange
    repository.roomInfo = const CallRoomInfo(
      isEncrypted: true,
      isDirect: false,
      canJoin: true,
      isVoiceRoom: false,
    );
    await controller().join('!room', isVideo: false);

    // Act
    repository.encryptions.add(null);
    await pumpEventQueue();

    // Assert
    expect(state(), isA<CallConnected>());
    expect(repository.calls, isNot(contains('disconnect')));
  });

  group('accountSwitch', () {
    late FakeCallRepository first;
    late FakeCallRepository second;
    late ProviderContainer switching;
    final firstClient = _FakeClient();
    final secondClient = _FakeClient();

    setUp(() {
      first = FakeCallRepository();
      second = FakeCallRepository();
      switching = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          _clientProvider.overrideWith(() => _ClientNotifier(firstClient)),
          activeMatrixClientProvider.overrideWith(
            (ref) => ref.watch(_clientProvider),
          ),
          callRepositoryProvider.overrideWith(
            (ref) => ref.watch(activeMatrixClientProvider) == firstClient
                ? first
                : second,
          ),
        ],
      );
      switching
          .read(loginHomeserverSummaryProvider.notifier)
          .set(
            summaryWithFoci([
              {'type': 'livekit', 'livekit_service_url': 'https://rtc.test'},
            ]),
          );
      switching.listen(callControllerProvider, (_, _) {});
    });

    test('accountSwitch_whileConnected_leavesWithTheFirstClient', () async {
      // Arrange
      await switching
          .read(callControllerProvider.notifier)
          .join('!room', isVideo: false);

      // Act
      switching.read(_clientProvider.notifier).set(secondClient);
      await pumpEventQueue();

      // Assert
      expect(switching.read(callControllerProvider), const CallState.idle());
      expect(first.calls, containsAllInOrder(['disconnect', 'leave !room']));
      expect(second.calls, isEmpty);
    });

    test('accountSwitch_whileConnecting_sendsNoMembership', () async {
      // Arrange
      first.connectGate = Completer<void>();
      final joining = switching
          .read(callControllerProvider.notifier)
          .join('!room', isVideo: false);
      await pumpEventQueue();

      // Act
      switching.read(_clientProvider.notifier).set(secondClient);
      await pumpEventQueue();
      first.connectGate!.complete();
      await joining;

      // Assert
      expect(switching.read(callControllerProvider), const CallState.idle());
      expect(first.calls.last, 'disconnect');
      expect(first.calls, isNot(contains('join !room video=false')));
      expect(second.calls, isEmpty);
    });
  });

  test('onRoomEncrypted_whenTheRoomIsGone_endsTheCallAsRoomNotFound', () async {
    // Arrange
    await controller().join('!room', isVideo: false);

    // Act
    repository.encryptions.addError(const CallRoomNotFoundException());
    await pumpEventQueue();

    // Assert
    expectEndedAs<CallRoomNotFoundException>();
  });
}

class _FakeClient extends Fake implements Client {}

final _clientProvider = NotifierProvider<_ClientNotifier, Client?>(
  () => _ClientNotifier(null),
);

class _ClientNotifier extends Notifier<Client?> {
  _ClientNotifier(this._initial);

  final Client? _initial;

  @override
  Client? build() => _initial;

  void set(Client? client) => state = client;
}
