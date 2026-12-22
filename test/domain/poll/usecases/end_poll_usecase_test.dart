import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/usecases/end_poll_usecase.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';

import '../../../pages/poll/fake_poll_source.dart';
import '../poll_fixtures.dart';

const _f = PollFixtures();
const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');

Future<int> _endsAfterEnding({required bool canEnd}) async {
  final source = FakePollSource();
  await EndPollUseCase(
    source: source,
    sendQueue: RoomSendQueueService(),
  ).execute(_ref, _f.poll().copyWith(canEnd: canEnd));
  return source.ends;
}

void main() {
  test('ends a poll I may end', () async {
    expect(await _endsAfterEnding(canEnd: true), 1);
  });

  test('sends nothing when I may not end the poll', () async {
    expect(await _endsAfterEnding(canEnd: false), 0);
  });

  test('waits for the sends already queued in the room', () async {
    final source = FakePollSource();
    final queue = RoomSendQueueService();
    final resumed = Completer<void>();
    final resume = queue.enqueue(_ref.roomId, () => resumed.future);
    final end = EndPollUseCase(
      source: source,
      sendQueue: queue,
    ).execute(_ref, _f.poll().copyWith(canEnd: true));
    await pumpEventQueue();
    expect(source.ends, 0);
    resumed.complete();
    await resume;
    await end;
    expect(source.ends, 1);
  });
}
