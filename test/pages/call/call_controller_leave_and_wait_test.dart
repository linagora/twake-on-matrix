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
    // Arrange
    await controller().join('!room', isVideo: false);
    final leaveGate = repository.leaveGate = Completer<void>();
    var done = false;

    // Act
    final waiting = controller().leaveAndWait().whenComplete(() => done = true);
    await pumpEventQueue();
    final doneWhileLeaving = done;
    leaveGate.complete();
    await waiting;

    // Assert
    expect(doneWhileLeaving, isFalse);
    expect(state(), isA<CallIdle>());
    expect(repository.calls, containsAllInOrder(['disconnect', 'leave !room']));
  });

  test('leaveAndWait_withoutACall_completesAtOnce', () async {
    // Act
    await controller().leaveAndWait();

    // Assert
    expect(state(), isA<CallIdle>());
    expect(repository.calls, isEmpty);
  });

  test('leaveAndWait_whenTheLeaveFails_completesWithoutThrowing', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    repository.leaveError = const CallConnectionFailedException();

    // Act & Assert
    await controller().leaveAndWait();
    expect(state(), isA<CallIdle>());
    expect(repository.calls, contains('leave !room'));
  });

  test('leaveAndWait_whenTheLeaveNeverAnswers_completesAfterTenSeconds', () {
    fakeAsync((async) {
      // Arrange
      controller().join('!room', isVideo: false);
      async.flushMicrotasks();
      repository.leaveGate = Completer<void>();
      var done = false;

      // Act
      controller().leaveAndWait().then((_) => done = true);
      async.elapse(const Duration(seconds: 9));
      final doneAfterNineSeconds = done;
      async.elapse(const Duration(seconds: 2));

      // Assert
      expect(doneAfterNineSeconds, isFalse);
      expect(done, isTrue);
    });
  });

  test('leaveAndWait_whileTheCallConnects_waitsForTheJoinToEnd', () async {
    // Arrange
    final gate = repository.connectGate = Completer<void>();
    final joining = controller().join('!room', isVideo: false);
    await pumpEventQueue();
    var done = false;

    // Act
    final waiting = controller().leaveAndWait().whenComplete(() => done = true);
    await pumpEventQueue();
    final doneWhileConnecting = done;
    gate.complete();
    await Future.wait([joining, waiting]);

    // Assert
    expect(doneWhileConnecting, isFalse);
    expect(state(), isA<CallIdle>());
    expect(repository.calls.last, 'disconnect');
    expect(repository.calls, isNot(contains('join !room video=false')));
  });

  test('leaveAndWait_whileTheCallConnectsForever_completesAfterTenSeconds', () {
    fakeAsync((async) {
      // Arrange
      repository.connectGate = Completer<void>();
      controller().join('!room', isVideo: false);
      async.flushMicrotasks();
      var done = false;

      // Act
      controller().leaveAndWait().then((_) => done = true);
      async.elapse(const Duration(seconds: 9));
      final doneAfterNineSeconds = done;
      async.elapse(const Duration(seconds: 2));

      // Assert
      expect(doneAfterNineSeconds, isFalse);
      expect(done, isTrue);
    });
  });

  test('leaveAndWait_whileAHangUpIsInProgress_waitsForIt', () async {
    // Arrange
    await controller().join('!room', isVideo: false);
    final leaveGate = repository.leaveGate = Completer<void>();
    final hangingUp = controller().leave();
    await pumpEventQueue();
    var done = false;

    // Act
    final waiting = controller().leaveAndWait().whenComplete(() => done = true);
    await pumpEventQueue();
    final doneWhileHangingUp = done;
    leaveGate.complete();
    await Future.wait([hangingUp, waiting]);

    // Assert
    expect(doneWhileHangingUp, isFalse);
    expect(
      repository.calls.where((call) => call == 'leave !room'),
      hasLength(1),
    );
  });

  test('leaveAndWait_whileAHangUpNeverAnswers_completesAfterTenSeconds', () {
    fakeAsync((async) {
      // Arrange
      controller().join('!room', isVideo: false);
      async.flushMicrotasks();
      repository.leaveGate = Completer<void>();
      controller().leave();
      async.flushMicrotasks();
      var done = false;

      // Act
      controller().leaveAndWait().then((_) => done = true);
      async.elapse(const Duration(seconds: 9));
      final doneAfterNineSeconds = done;
      async.elapse(const Duration(seconds: 2));

      // Assert
      expect(doneAfterNineSeconds, isFalse);
      expect(done, isTrue);
    });
  });
}
