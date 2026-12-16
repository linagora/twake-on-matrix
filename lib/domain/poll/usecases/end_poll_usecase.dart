import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';

class EndPollUseCase {
  const EndPollUseCase({
    required PollSource source,
    required RoomSendQueueService sendQueue,
  }) : _source = source,
       _sendQueue = sendQueue;

  final PollSource _source;
  final RoomSendQueueService _sendQueue;

  Future<({Future<void> sent})> execute(PollRef pollRef, Poll poll) async {
    if (!poll.canEnd) return (sent: Future<void>.value());
    return _sendQueue.enqueue(pollRef.roomId, () => _source.end(pollRef));
  }
}
