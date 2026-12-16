import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/policy/poll_choice.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';

class VotePollUseCase {
  const VotePollUseCase({
    required PollSource source,
    required PollChoice choice,
    required RoomSendQueueService sendQueue,
  }) : _source = source,
       _choice = choice,
       _sendQueue = sendQueue;

  final PollSource _source;
  final PollChoice _choice;
  final RoomSendQueueService _sendQueue;

  Future<({Future<void> sent})> execute(
    PollRef pollRef,
    Poll poll,
    String optionId,
  ) async {
    final optionIds = _choice.next(poll, optionId);
    if (optionIds == null) return (sent: Future<void>.value());
    return _sendQueue.enqueue(
      pollRef.roomId,
      () => _source.vote(pollRef, optionIds),
    );
  }
}
