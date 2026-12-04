import 'package:twake_chat/domain/poll/entities/new_poll.dart';

abstract interface class NewPollSource {
  Future<void> startPoll(String roomId, NewPoll poll);
}
