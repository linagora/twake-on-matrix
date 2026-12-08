import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';

class ScheduledContentWriter {
  const ScheduledContentWriter();

  static const _emoteCommand = '/me ';

  Map<String, Object?> write(
    Room room,
    String text, {
    Event? replied,
    Map<String, Object?>? keptMentions,
  }) {
    final isEmote = text.toLowerCase().startsWith(_emoteCommand);
    if (!isEmote && _isCommand(room.client, text)) {
      throw const ScheduledMessageCommandNotSupported();
    }
    final body = isEmote ? text.substring(_emoteCommand.length) : text;
    final mentions = _mentions(room, body, replied, keptMentions);
    return {
      ...room.getEventContentFromMsgText(
        message: body,
        msgtype: isEmote ? MessageTypes.Emote : MessageTypes.Text,
      ),
      if (mentions.isNotEmpty) 'm.mentions': mentions,
      if (replied != null)
        'm.relates_to': {
          'm.in_reply_to': {'event_id': replied.eventId},
        },
    };
  }

  bool _isCommand(Client client, String text) {
    if (!text.startsWith('/')) return false;
    final name = text.substring(1).split(' ').first.toLowerCase();
    return client.commands.containsKey(name);
  }

  Map<String, Object?> _mentions(
    Room room,
    String body,
    Event? replied,
    Map<String, Object?>? kept,
  ) {
    final fragments = [
      for (final part in body.split('@').skip(1))
        part.startsWith('[')
            ? '@${part.split(']').first}]'
            : '@${part.split(RegExp(r'\s+')).first}',
    ];
    final mentionsRoom = fragments.remove('@room') || kept?['room'] == true;
    final userIds = {
      ...?kept?.tryGetList<String>('user_ids'),
      for (final fragment in fragments)
        fragment.isValidMatrixIdStrict() ? fragment : room.getMention(fragment),
      replied?.senderId,
    }.nonNulls.where((id) => id != room.client.userID).toList();
    return {
      if (mentionsRoom) 'room': true,
      if (userIds.isNotEmpty) 'user_ids': userIds,
    };
  }
}
