import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' show Client;
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_controller.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/do_not_disturb_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';

import '../../../domain/call/fake_call_repository.dart';
import '../../../domain/presence/fake_own_status_repository.dart';
import '../call_controller_test.dart' show summaryWithFoci;

CallRing _ring(String eventId, {String roomId = '!dm'}) => CallRing(
  eventId: eventId,
  room: CallRoom(roomId),
  senderId: '@alice:hs.test',
  isVideo: false,
  expiresAt: DateTime(2100),
  roomName: 'Alice',
  isDirect: true,
);

class _FakeClient extends Fake implements Client {}

class _ActiveClient extends Notifier<Client?> {
  @override
  Client? build() => null;

  void set(Client? client) => state = client;
}

final _activeClientProvider = NotifierProvider<_ActiveClient, Client?>(
  _ActiveClient.new,
);

class _ActiveUser extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? userId) => state = userId;
}

final _activeUserProvider = NotifierProvider<_ActiveUser, String?>(
  _ActiveUser.new,
);

class _RuleRepository extends FakeOwnStatusRepository {
  final rule = StreamController<bool>.broadcast();

  @override
  Stream<bool> watchDoNotDisturb() => rule.stream;
}

void main() {
  late FakeCallRepository repository;
  late ProviderContainer container;

  IncomingCallController controller() =>
      container.read(incomingCallControllerProvider.notifier);

  IncomingCallState state() => container.read(incomingCallControllerProvider);

  List<Override> callOverrides() => [
    callRepositoryProvider.overrideWithValue(repository),
    activeMatrixClientProvider.overrideWithValue(null),
  ];

  Future<void> ring(List<CallRing> rings) async {
    repository.rings.add(rings);
    await pumpEventQueue();
  }

  setUp(() {
    repository = FakeCallRepository();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: callOverrides(),
    );
    container
        .read(loginHomeserverSummaryProvider.notifier)
        .set(
          summaryWithFoci([
            {'type': 'livekit', 'livekit_service_url': 'https://rtc.test/'},
          ]),
        );
    container.listen(incomingCallControllerProvider, (_, _) {});
  });

  group('doNotDisturb', () {
    Future<ProviderContainer> listenWith(Stream<bool> Function() rule) async {
      final muted = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          ...callOverrides(),
          activeDoNotDisturbProvider.overrideWith((ref) => rule()),
        ],
      );
      muted.listen(incomingCallControllerProvider, (_, _) {});
      await pumpEventQueue();
      return muted;
    }

    Future<ProviderContainer> ringWith(
      List<CallRing> rings, {
      required bool isOn,
    }) async {
      final muted = await listenWith(() => Stream.value(isOn));
      await ring(rings);
      return muted;
    }

    Future<(ProviderContainer, StreamController<bool>)> watchRule() async {
      final rule = StreamController<bool>.broadcast();
      return (await listenWith(() => rule.stream), rule);
    }

    test(
      'a call waits while the rule is unknown and rings once it is off',
      () async {
        final (muted, rule) = await watchRule();
        await ring([_ring('r1')]);

        expect(
          muted.read(incomingCallControllerProvider),
          const IncomingCallState.quiet(),
        );

        rule.add(false);
        await pumpEventQueue();

        expect(
          muted.read(incomingCallControllerProvider),
          isA<IncomingCallRinging>(),
        );
      },
    );

    test('a call rings when the rule cannot be read', () async {
      final (muted, rule) = await watchRule();
      rule.addError(Exception('push rules unreadable'));
      await ring([_ring('r1')]);

      expect(
        muted.read(incomingCallControllerProvider),
        isA<IncomingCallRinging>(),
      );
    });

    test('turning it on while a call rings silences it', () async {
      final (muted, rule) = await watchRule();
      rule.add(false);
      await ring([_ring('r1')]);

      rule.add(true);
      await pumpEventQueue();

      expect(
        muted.read(incomingCallControllerProvider),
        const IncomingCallState.quiet(),
      );
    });

    test('turning it off lets a silenced call ring', () async {
      final (muted, rule) = await watchRule();
      rule.add(true);
      await ring([_ring('r1')]);

      rule.add(false);
      await pumpEventQueue();

      expect(
        muted.read(incomingCallControllerProvider),
        isA<IncomingCallRinging>(),
      );
    });

    test(
      'a switch to another account waits for the rule of that account',
      () async {
        const alice = '@alice:hs.test';
        const bob = '@bob:hs.test';
        final aliceStatus = _RuleRepository();
        final bobStatus = _RuleRepository();
        final users = ProviderContainer.test(
          retry: (_, _) => null,
          overrides: [
            callRepositoryProvider.overrideWithValue(repository),
            activeMatrixClientProvider.overrideWithValue(null),
            activeUserIdProvider.overrideWith(
              (ref) => ref.watch(_activeUserProvider),
            ),
            ownStatusRepositoryProvider(alice).overrideWithValue(aliceStatus),
            ownStatusRepositoryProvider(bob).overrideWithValue(bobStatus),
          ],
        );
        users.listen(incomingCallControllerProvider, (_, _) {});
        users.read(_activeUserProvider.notifier).set(alice);
        await pumpEventQueue();
        aliceStatus.rule.add(false);
        await pumpEventQueue();

        users.read(_activeUserProvider.notifier).set(bob);
        await ring([_ring('r1')]);

        expect(
          users.read(incomingCallControllerProvider),
          const IncomingCallState.quiet(),
        );

        bobStatus.rule.add(true);
        await pumpEventQueue();

        expect(
          users.read(incomingCallControllerProvider),
          const IncomingCallState.quiet(),
        );
      },
    );

    test('nothing rings while it is on', () async {
      final muted = await ringWith([_ring('r1')], isOn: true);

      expect(
        muted.read(incomingCallControllerProvider),
        const IncomingCallState.quiet(),
      );
    });

    test('a call rings while it is off', () async {
      final muted = await ringWith([_ring('r1')], isOn: false);

      expect(
        muted.read(incomingCallControllerProvider),
        isA<IncomingCallRinging>(),
      );
    });

    test('taking one ring while it is on does not ring the next', () async {
      final muted = await ringWith([_ring('r1'), _ring('r2')], isOn: true);

      muted.read(incomingCallControllerProvider.notifier).take(_ring('r1'));

      expect(
        muted.read(incomingCallControllerProvider),
        const IncomingCallState.quiet(),
      );
    });
  });

  group('accountChange', () {
    final first = _FakeClient();
    late FakeCallRepository firstRepository;
    late ProviderContainer accounts;

    IncomingCallState ringState() =>
        accounts.read(incomingCallControllerProvider);

    setUp(() async {
      firstRepository = FakeCallRepository();
      accounts = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          activeMatrixClientProvider.overrideWith(
            (ref) => ref.watch(_activeClientProvider),
          ),
          callRepositoryProvider.overrideWith(
            (ref) => identical(ref.watch(activeMatrixClientProvider), first)
                ? firstRepository
                : FakeCallRepository(),
          ),
        ],
      );
      accounts.listen(incomingCallControllerProvider, (_, _) {});
      accounts.read(_activeClientProvider.notifier).set(first);
      await pumpEventQueue();
      firstRepository.rings.add([_ring(r'$ring')]);
      await pumpEventQueue();
      expect(ringState(), isA<IncomingCallRinging>());
    });

    test('switchToAnotherAccount_whileItRings_goesQuiet', () async {
      // Act
      accounts.read(_activeClientProvider.notifier).set(_FakeClient());
      await pumpEventQueue();

      // Assert
      expect(ringState(), const IncomingCallState.quiet());
    });

    test('logout_whileItRings_goesQuiet', () async {
      // Act
      accounts.read(_activeClientProvider.notifier).set(null);
      await pumpEventQueue();

      // Assert
      expect(ringState(), const IncomingCallState.quiet());
    });
  });

  test('build_withNoRing_isQuiet', () {
    // Assert
    expect(state(), const IncomingCallState.quiet());
  });

  test('aRing_rings', () async {
    // Act
    await ring([_ring(r'$ring')]);

    // Assert
    expect(
      state(),
      IncomingCallState.ringing(ring: _ring(r'$ring'), isInCall: false),
    );
  });

  test('aRingThatStops_goesQuiet', () async {
    // Arrange
    await ring([_ring(r'$ring')]);

    // Act: lapsed, declined or answered on another device.
    await ring([]);

    // Assert
    expect(state(), const IncomingCallState.quiet());
  });

  test('decline_goesQuietAtOnceAndSendsTheDecline', () async {
    // Arrange
    await ring([_ring(r'$ring')]);

    // Act
    final declining = controller().decline();

    // Assert
    expect(state(), const IncomingCallState.quiet());
    await declining;
    expect(repository.calls, contains(r'decline $ring'));
    await ring([_ring(r'$ring')]);
    expect(state(), const IncomingCallState.quiet());
  });

  test('decline_whenItCannotBeSent_staysQuiet', () async {
    // Arrange
    repository.declineError = const CallMembershipFailedException();
    await ring([_ring(r'$ring')]);

    // Act
    await controller().decline();

    // Assert
    expect(state(), const IncomingCallState.quiet());
  });

  test('decline_showsTheNextRing', () async {
    // Arrange
    await ring([_ring(r'$one'), _ring(r'$two', roomId: '!other')]);

    // Act
    await controller().decline();

    // Assert
    expect(
      state(),
      IncomingCallState.ringing(
        ring: _ring(r'$two', roomId: '!other'),
        isInCall: false,
      ),
    );
  });

  test('answer_joinsTheCallAudioOnly', () async {
    // Arrange
    await ring([_ring(r'$ring')]);

    // Act
    final answered = controller().answer();
    await pumpEventQueue();

    // Assert
    expect(answered, _ring(r'$ring'));
    expect(state(), const IncomingCallState.quiet());
    expect(repository.calls, contains('join !dm video=false'));
    expect(repository.calls, isNot(contains(r'decline $ring')));
    expect(container.read(callControllerProvider), isA<CallConnected>());
  });

  test('answer_withNothingRinging_doesNothing', () {
    // Act
    final answered = controller().answer();

    // Assert
    expect(answered, isNull);
    expect(container.read(callControllerProvider), const CallState.idle());
  });

  test('aRingDuringAnotherCall_ringsAsInCall', () async {
    // Arrange
    await container
        .read(callControllerProvider.notifier)
        .join('!room', isVideo: false);

    // Act
    await ring([_ring(r'$ring')]);

    // Assert
    expect(
      state(),
      IncomingCallState.ringing(ring: _ring(r'$ring'), isInCall: true),
    );
  });

  test('answer_duringAnotherCall_leavesItFirst', () async {
    // Arrange
    await container
        .read(callControllerProvider.notifier)
        .join('!room', isVideo: false);
    await ring([_ring(r'$ring')]);

    // Act
    controller().answer();
    await pumpEventQueue();

    // Assert
    expect(
      repository.calls,
      containsAllInOrder(['leave !room', 'join !dm video=false']),
    );
    expect(
      container.read(callControllerProvider),
      isA<CallConnected>().having((call) => call.roomId, 'roomId', '!dm'),
    );
  });

  test('answer_whileAnotherCallConnects_joinsOnceItIsCancelled', () async {
    // Arrange
    final connecting = Completer<void>();
    repository.connectGate = connecting;
    final first = container
        .read(callControllerProvider.notifier)
        .join('!room', isVideo: false);
    await pumpEventQueue();
    await ring([_ring(r'$ring')]);

    // Act
    controller().answer();
    await pumpEventQueue();
    repository.connectGate = null;
    connecting.complete();
    await first;
    await pumpEventQueue();

    // Assert
    expect(repository.calls, contains('join !dm video=false'));
    expect(repository.calls, isNot(contains('join !room video=false')));
    expect(
      container.read(callControllerProvider),
      isA<CallConnected>().having((call) => call.roomId, 'roomId', '!dm'),
    );
  });

  test('aRingOfTheCallThisDeviceIsIn_isQuiet', () async {
    // Arrange
    await container
        .read(callControllerProvider.notifier)
        .join('!dm', isVideo: false);

    // Act
    await ring([_ring(r'$ring')]);

    // Assert
    expect(state(), const IncomingCallState.quiet());
  });

  group('a ring shown full screen from its notification', () {
    test('take_beforeTheRingIsSynced_keepsTheBannerQuiet', () async {
      // Act
      controller().take(_ring(r'$ring'));
      await ring([_ring(r'$ring')]);

      // Assert
      expect(state(), const IncomingCallState.quiet());
    });

    test('take_staysQuietWhenTheRingComesBack', () async {
      // Arrange
      await ring([_ring(r'$ring')]);
      controller().take(_ring(r'$ring'));

      // Act: a sync without the ring, then one with it again.
      await ring([]);
      await ring([_ring(r'$ring')]);

      // Assert
      expect(state(), const IncomingCallState.quiet());
    });

    test('take_leavesTheOtherRingsToTheBanner', () async {
      // Act
      controller().take(_ring(r'$one'));
      await ring([_ring(r'$one'), _ring(r'$two', roomId: '!other')]);

      // Assert
      expect(
        state(),
        IncomingCallState.ringing(
          ring: _ring(r'$two', roomId: '!other'),
          isInCall: false,
        ),
      );
    });

    test('answerRing_joinsTheCallAudioOnly', () async {
      // Act
      controller().answerRing(_ring(r'$ring'));
      await pumpEventQueue();
      await ring([_ring(r'$ring')]);

      // Assert
      expect(repository.calls, contains('join !dm video=false'));
      expect(state(), const IncomingCallState.quiet());
    });

    test('declineRing_sendsTheDecline', () async {
      // Act
      await controller().declineRing(_ring(r'$ring'));
      await ring([_ring(r'$ring')]);

      // Assert
      expect(repository.calls, contains(r'decline $ring'));
      expect(state(), const IncomingCallState.quiet());
    });

    test('declineRing_whenItCannotBeSent_doesNotThrow', () async {
      // Arrange
      repository.declineError = const CallMembershipFailedException();

      // Act
      await controller().declineRing(_ring(r'$ring'));

      // Assert
      expect(repository.calls, contains(r'decline $ring'));
    });
  });
}
