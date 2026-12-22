import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';

import '../../domain/call/fake_call_repository.dart';
import 'call_controller_test.dart' show summaryWithFoci;

void main() {
  late FakeCallRepository repository;
  late ProviderContainer container;

  CallController controller() =>
      container.read(callControllerProvider.notifier);

  CallState state() => container.read(callControllerProvider);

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

  test('leaveAndWait_inACall_completesOnceTheMembershipEnded', () async {
    await controller().join('!room', isVideo: false);
    final leaveGate = repository.leaveGate = Completer<void>();
    var done = false;

    final waiting = controller().leaveAndWait().whenComplete(() => done = true);
    await pumpEventQueue();
    final doneWhileLeaving = done;
    leaveGate.complete();
    await waiting;

    expect(doneWhileLeaving, isFalse);
    expect(state(), isA<CallIdle>());
    expect(repository.calls, containsAllInOrder(['disconnect', 'leave !room']));
  });

  test('leaveAndWait_withoutACall_completesAtOnce', () async {
    await controller().leaveAndWait();

    expect(state(), isA<CallIdle>());
    expect(repository.calls, isEmpty);
  });

  test('leaveAndWait_whenTheLeaveFails_completesWithoutThrowing', () async {
    await controller().join('!room', isVideo: false);
    repository.leaveError = const CallConnectionFailedException();

    await controller().leaveAndWait();
    expect(state(), isA<CallIdle>());
    expect(repository.calls, contains('leave !room'));
  });

  test('leaveAndWait_whileTheCallConnects_waitsForTheJoinToEnd', () async {
    final gate = repository.connectGate = Completer<void>();
    final joining = controller().join('!room', isVideo: false);
    await pumpEventQueue();
    var done = false;

    final waiting = controller().leaveAndWait().whenComplete(() => done = true);
    await pumpEventQueue();
    final doneWhileConnecting = done;
    gate.complete();
    await Future.wait([joining, waiting]);

    expect(doneWhileConnecting, isFalse);
    expect(state(), isA<CallIdle>());
    expect(repository.calls.last, 'disconnect');
    expect(repository.calls, isNot(contains('join !room video=false')));
  });

  test(
    'leaveAndWait_whenTheJoinEndsConnectedAfterTheCancel_endsTheMembershipFirst',
    () async {
      final gate = repository.joinGate = Completer<void>();
      final joining = controller().join('!room', isVideo: false);
      await pumpEventQueue();
      var done = false;

      final waiting = controller().leaveAndWait().whenComplete(
        () => done = true,
      );
      await pumpEventQueue();
      final doneWhileJoining = done;
      gate.complete();
      await Future.wait([joining, waiting]);

      expect(doneWhileJoining, isFalse);
      expect(state(), isA<CallIdle>());
      expect(
        repository.calls.indexOf('leave !room'),
        greaterThan(repository.calls.indexOf('join !room video=false')),
      );
      expect(repository.calls, contains('join !room video=false'));
    },
  );

  test('leave_whenParticipantsArriveAfterTheHangUp_staysIdle', () async {
    await controller().join('!room', isVideo: false);

    await controller().leave();
    repository.participants.add(const []);
    await pumpEventQueue();

    expect(state(), isA<CallIdle>());
  });

  test('leaveAndWait_whileAHangUpIsInProgress_waitsForIt', () async {
    await controller().join('!room', isVideo: false);
    final leaveGate = repository.leaveGate = Completer<void>();
    final hangingUp = controller().leave();
    await pumpEventQueue();
    var done = false;

    final waiting = controller().leaveAndWait().whenComplete(() => done = true);
    await pumpEventQueue();
    final doneWhileHangingUp = done;
    leaveGate.complete();
    await Future.wait([hangingUp, waiting]);

    expect(doneWhileHangingUp, isFalse);
    expect(
      repository.calls.where((call) => call == 'leave !room'),
      hasLength(1),
    );
  });

  final neverAnsweringCases = <(String, void Function(FakeAsync))>[
    (
      'leaveAndWait_whenTheLeaveNeverAnswers_completesAfterTenSeconds',
      (async) {
        controller().join('!room', isVideo: false);
        async.flushMicrotasks();
        repository.leaveGate = Completer<void>();
      },
    ),
    (
      'leaveAndWait_whileTheCallConnectsForever_completesAfterTenSeconds',
      (async) {
        repository.connectGate = Completer<void>();
        controller().join('!room', isVideo: false);
        async.flushMicrotasks();
      },
    ),
    (
      'leaveAndWait_whileAHangUpNeverAnswers_completesAfterTenSeconds',
      (async) {
        controller().join('!room', isVideo: false);
        async.flushMicrotasks();
        repository.leaveGate = Completer<void>();
        controller().leave();
        async.flushMicrotasks();
      },
    ),
  ];

  for (final (name, arrange) in neverAnsweringCases) {
    test(name, () {
      fakeAsync((async) {
        arrange(async);
        var done = false;

        controller().leaveAndWait().then((_) => done = true);
        async.elapse(const Duration(seconds: 9));
        final doneAfterNineSeconds = done;
        async.elapse(const Duration(seconds: 2));

        expect(doneAfterNineSeconds, isFalse);
        expect(done, isTrue);
      });
    });
  }
}
