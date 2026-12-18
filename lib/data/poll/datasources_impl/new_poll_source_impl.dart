import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/poll/models/poll_event_writer.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/sources/new_poll_source.dart';

class NewPollSourceImpl implements NewPollSource {
  NewPollSourceImpl(this._client, {PollEventWriter? writer})
    : _writer = writer ?? PollEventWriter();

  final Client _client;
  final PollEventWriter _writer;

  @override
  Future<void> startPoll(String roomId, NewPoll poll) async {
    final room = _client.getRoomById(roomId);
    if (room == null) throw PollStartFailed(roomId);
    String? eventId;
    try {
      eventId = await room.sendEvent(
        _writer.start(poll),
        type: PollEventContent.startType,
      );
    } on Exception catch (e, s) {
      Logs().e('NewPollSourceImpl::startPoll() failed', e, s);
    }
    if (eventId == null) throw PollStartFailed(roomId);
  }
}
