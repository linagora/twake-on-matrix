import 'dart:async';

import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';

class FakePollSource implements PollSource {
  final snapshots = StreamController<PollSnapshot>.broadcast();
  final votes = <List<String>>[];
  var ends = 0;
  Object? failure;
  Completer<void>? gate;
  final answers = <Completer<void>>[];

  @override
  Stream<PollSnapshot> watchPoll(PollRef poll) => snapshots.stream;

  @override
  Future<({Future<void> sent})> vote(
    PollRef poll,
    List<String> optionIds,
  ) async {
    final error = failure;
    if (error != null) throw error;
    votes.add(optionIds);
    await gate?.future;
    return (sent: _answer());
  }

  @override
  Future<({Future<void> sent})> end(PollRef poll) async {
    final error = failure;
    if (error != null) throw error;
    ends++;
    return (sent: _answer());
  }

  Future<void> _answer() =>
      answers.isEmpty ? Future<void>.value() : answers.removeAt(0).future;
}
