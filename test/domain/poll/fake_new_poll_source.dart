import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/sources/new_poll_source.dart';

class FakeNewPollSource implements NewPollSource {
  final started = <({String roomId, NewPoll poll})>[];
  Object? failure;

  @override
  Future<void> startPoll(String roomId, NewPoll poll) async {
    final error = failure;
    if (error != null) throw error;
    started.add((roomId: roomId, poll: poll));
  }
}
