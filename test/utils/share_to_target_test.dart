import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/model/chat/chat_router_input_argument.dart';
import 'package:twake_chat/utils/share_to_target.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';

import '../fake_client.dart';
import 'share_test_support.dart';

/// Need (PR #4072, threads on receive_sharing_intent_mixin.dart and
/// share_to_room.dart): a share keeps its own payload and its own target.
/// - a second share arriving while the first waits (file conversion, account
///   switch) never sends content to the other one's room;
/// - when the account switch does not succeed (superseded, unavailable,
///   unknown), nothing is sent to the target room; the caller keeps the
///   payload and opens the picker (the function returns null, and does not
///   touch the payload it was given).
///
/// Seam (to be written by the code author), lib/utils/share_to_target.dart,
/// no read of MatrixState and no package:matrix import under lib/pages,
/// lib/widgets, lib/presentation:
///   class PendingShare { const PendingShare({this.content, this.files = const []});
///     final Map<String, dynamic>? content;          // a text event content
///     final List<Map<String, dynamic>?> files; }    // {'msgtype': shareFileEventType, 'file': MatrixFile}
///   Future<RoomRoute?> shareToTarget({
///     required ShareTargetRoom target,
///     required PendingShare share,
///     required Client? activeClient,
///     required Future<SetActiveClientState> Function(Client) setActiveClient,
///   })
/// Returns the route to open, or null when nothing was sent.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    alice = await getClient();
    bob = FakeAccount('@bob:other.org');
  });

  _sendTests();
  _concurrentShareTests();
  _failedSwitchTests();
}

late Client alice;
late Client bob;

void _sendTests() {
  test('a text goes to the room of the target on the active account', () async {
    final room = addRecordingRoom(alice, '!a:example.org');

    final route = await shareToTarget(
      target: (client: alice, room: room),
      share: text('hello'),
      activeClient: alice,
      setActiveClient: never,
    );

    expect(bodies(room), ['hello']);
    expect(route?.roomid, '!a:example.org');
  });

  test('files go to the room that opens, never sent as events', () async {
    final room = addRecordingRoom(alice, '!a:example.org');

    final route = await shareToTarget(
      target: (client: alice, room: room),
      share: file('a.pdf'),
      activeClient: alice,
      setActiveClient: never,
    );

    expect(room.sent, isEmpty);
    expect(
      (route?.$extra as ChatRouterInputArgument).type,
      ChatRouterInputArgumentType.share,
    );
    expect(fileNames(route), ['a.pdf']);
  });

  test('the account of the target is made active first', () async {
    final room = addRecordingRoom(bob, '!b:other.org');
    final switched = <Client>[];

    await shareToTarget(
      target: (client: bob, room: room),
      share: text('hello'),
      activeClient: alice,
      setActiveClient: (c) async {
        switched.add(c);
        return SetActiveClientState.success;
      },
    );

    expect(switched, [bob]);
    expect(bodies(room), ['hello']);
  });
}

void _concurrentShareTests() {
  test('a second text share arriving during the account switch of the first '
      'sends each text to its own room', () async {
    final roomA = addRecordingRoom(bob, '!a:other.org');
    final roomB = addRecordingRoom(alice, '!b:example.org');
    final switchDone = Completer<SetActiveClientState>();

    final first = shareToTarget(
      target: (client: bob, room: roomA),
      share: text('first'),
      activeClient: alice,
      setActiveClient: (_) => switchDone.future,
    );
    final second = shareToTarget(
      target: (client: alice, room: roomB),
      share: text('second'),
      activeClient: alice,
      setActiveClient: never,
    );
    switchDone.complete(SetActiveClientState.success);
    await Future.wait([first, second]);

    expect(bodies(roomA), ['first']);
    expect(bodies(roomB), ['second']);
  });

  test('a second file share during the account switch of the first keeps '
      'each file for its own room', () async {
    final roomA = addRecordingRoom(bob, '!a:other.org');
    final roomB = addRecordingRoom(alice, '!b:example.org');
    final switchDone = Completer<SetActiveClientState>();

    final first = shareToTarget(
      target: (client: bob, room: roomA),
      share: file('first.pdf'),
      activeClient: alice,
      setActiveClient: (_) => switchDone.future,
    );
    final second = await shareToTarget(
      target: (client: alice, room: roomB),
      share: file('second.pdf'),
      activeClient: alice,
      setActiveClient: never,
    );
    switchDone.complete(SetActiveClientState.success);
    final firstRoute = await first;

    expect(firstRoute?.roomid, '!a:other.org');
    expect(fileNames(firstRoute), ['first.pdf']);
    expect(second?.roomid, '!b:example.org');
    expect(fileNames(second), ['second.pdf']);
  });
}

void _failedSwitchTests() {
  for (final result in [
    SetActiveClientState.superseded,
    SetActiveClientState.unavailable,
    SetActiveClientState.unknownClient,
  ]) {
    test('account switch ends $result: nothing is sent to the target room, '
        'the share stays available', () async {
      final room = addRecordingRoom(bob, '!b:other.org');
      final share = text('hello');

      final route = await shareToTarget(
        target: (client: bob, room: room),
        share: share,
        activeClient: alice,
        setActiveClient: (_) async => result,
      );

      expect(route, isNull);
      expect(room.sent, isEmpty);
      expect(share.content?['body'], 'hello');
    });

    test(
      'account switch ends $result: files are not handed to the room',
      () async {
        final room = addRecordingRoom(bob, '!b:other.org');
        final share = file('a.pdf');

        final route = await shareToTarget(
          target: (client: bob, room: room),
          share: share,
          activeClient: alice,
          setActiveClient: (_) async => result,
        );

        expect(route, isNull);
        expect(share.files, hasLength(1));
      },
    );
  }

  test('the switch throwing sends nothing to the target room', () async {
    final room = addRecordingRoom(bob, '!b:other.org');

    Object? error;
    try {
      await shareToTarget(
        target: (client: bob, room: room),
        share: text('hello'),
        activeClient: alice,
        setActiveClient: (_) async => throw StateError('boom'),
      );
    } catch (e) {
      error = e;
    }

    expect(room.sent, isEmpty);
    // either a null route or a thrown error is acceptable, never a send
    expect(error == null || error is StateError, isTrue);
  });
}
