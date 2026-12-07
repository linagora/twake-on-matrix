import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/policy/new_poll_rules.dart';
import 'package:twake_chat/domain/poll/sources/new_poll_source.dart';

class StartPollUseCase {
  const StartPollUseCase({
    required NewPollSource source,
    required NewPollRules rules,
  }) : _source = source,
       _rules = rules;

  final NewPollSource _source;
  final NewPollRules _rules;

  Future<void> execute(String roomId, NewPoll poll) async {
    final checked = _rules.read(
      question: poll.question,
      options: poll.options,
      allowsMultipleAnswers: poll.maxSelections > 1,
    );
    if (checked == null) throw PollStartFailed(roomId);
    await _source.startPoll(roomId, checked);
  }
}
