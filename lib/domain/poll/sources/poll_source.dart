import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';

abstract interface class PollSource {
  Stream<PollSnapshot> watchPoll(PollRef poll);

  Future<void> vote(PollRef poll, List<String> optionIds);

  Future<void> end(PollRef poll);
}
