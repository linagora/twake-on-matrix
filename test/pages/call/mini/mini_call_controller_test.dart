import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/pages/call/mini/mini_call_controller.dart';
import 'package:twake_chat/pages/call/mini/mini_call_state.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';

import '../../../domain/call/fake_call_repository.dart';
import '../call_controller_test.dart' show summaryWithFoci;

const _roomId = '!room:hs.test';
const _shown = MiniCallState.shown(
  roomId: _roomId,
  title: 'Team',
  peopleCount: 0,
);

void main() {
  late FakeCallRepository repository;
  late ProviderContainer container;

  CallController calls() => container.read(callControllerProvider.notifier);

  MiniCallController mini() =>
      container.read(miniCallControllerProvider.notifier);

  MiniCallState state() => container.read(miniCallControllerProvider);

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
            {'type': 'livekit', 'livekit_service_url': 'https://rtc.test/'},
          ]),
        );
    container.listen(miniCallControllerProvider, (_, _) {});
  });

  test('build_always_isHidden', () {
    // Assert
    expect(state(), const MiniCallState.hidden());
  });

  test(
    'minimize_inTheConnectedCallOfTheRoom_showsTheBandAndStaysInIt',
    () async {
      // Arrange
      await calls().join(_roomId, isVideo: false);

      // Act
      mini().minimizeOrLeave(roomId: _roomId, title: 'Team');
      await pumpEventQueue();

      // Assert
      expect(state(), _shown);
      expect(container.read(callControllerProvider), isA<CallConnected>());
      expect(repository.calls, isNot(contains('leave $_roomId')));
    },
  );

  test('minimize_whileConnecting_leavesTheCall', () async {
    // Arrange
    final joining = calls().join(_roomId, isVideo: false);

    // Act
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');
    await joining;

    // Assert
    expect(state(), const MiniCallState.hidden());
    expect(container.read(callControllerProvider), const CallState.idle());
  });

  test('minimize_whenTheCallIsInAnotherRoom_keepsItAndShowsNoBand', () async {
    // Arrange
    await calls().join('!other:hs.test', isVideo: false);

    // Act
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');
    await pumpEventQueue();

    // Assert
    expect(state(), const MiniCallState.hidden());
    expect(
      container.read(callControllerProvider),
      isA<CallConnected>().having((c) => c.roomId, 'roomId', '!other:hs.test'),
    );
  });

  test('expand_theRoomOfTheBand_hidesIt', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    mini().expand(_roomId);

    // Assert
    expect(state(), const MiniCallState.hidden());
  });

  test('expand_anotherRoom_keepsTheBand', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    mini().expand('!other:hs.test');

    // Assert
    expect(state(), _shown);
  });

  test('hangUp_fromTheBand_leavesTheCallAndHidesTheBand', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    await mini().hangUp();

    // Assert
    expect(repository.calls, contains('leave $_roomId'));
    expect(state(), const MiniCallState.hidden());
  });

  test('build_whenTheCallEndsElsewhere_hidesTheBand', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    await calls().leave();

    // Assert
    expect(state(), const MiniCallState.hidden());
  });

  test('build_whenAnotherCallStarts_hidesTheBand', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    await calls().switchTo('!other:hs.test', isVideo: false);

    // Assert
    expect(state(), const MiniCallState.hidden());
  });

  test('build_whenPeopleJoinTheMinimizedCall_countsThem', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    repository.participants.add([
      participant('@bob:hs.test:BOB', isLocal: true),
      participant('@alice:hs.test:ALICE'),
    ]);
    await pumpEventQueue();

    // Assert
    expect(
      state(),
      const MiniCallState.shown(roomId: _roomId, title: 'Team', peopleCount: 2),
    );
  });
  test('build_whenTheMinimizedCallFails_keepsTheReason', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    repository.participants.addError(const CallConnectionFailedException());
    await pumpEventQueue();

    // Assert
    expect(
      state(),
      const MiniCallState.failed(error: CallConnectionFailedException()),
    );
  });

  test('build_whenOnePersonJoinsFromTwoDevices_countsThemOnce', () async {
    // Arrange
    await calls().join(_roomId, isVideo: false);
    mini().minimizeOrLeave(roomId: _roomId, title: 'Team');

    // Act
    repository.participants.add([
      participant('@bob:hs.test:BOB', isLocal: true),
      participant('@alice:hs.test:PHONE'),
      participant('@alice:hs.test:LAPTOP'),
    ]);
    await pumpEventQueue();

    // Assert
    expect((state() as MiniCallShown).peopleCount, 2);
  });
}
