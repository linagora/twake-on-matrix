import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/utils/voip/video_call_helper.dart';

const String silentContentKey = 'app.twake.chat.silent';

extension EventCustomContentExtension on Event {
  static const Set<String> _droppedKeys = {
    'msgtype',
    'body',
    'format',
    'formatted_body',
    VideoCallHelper.callUrlKey,
    CallEventTypes.callThreadKey,
    BotCommandPolicy.contentKey,
  };

  static const List<String> _textNamespaces = ['m.', 'org.matrix.msc1767.'];

  Map<String, Object?> get customContent {
    final Map<String, Object?> current =
        content.tryGetMap<String, Object?>('m.new_content') ?? content;
    return {
      for (final MapEntry(:key, :value) in current.entries)
        if (!_droppedKeys.contains(key) && !_textNamespaces.any(key.startsWith))
          key: value,
    };
  }

  bool get isSilent => content[silentContentKey] == true;
}

extension RoomTextContentExtension on Room {
  bool isKnownCommand(String text) {
    if (!text.startsWith('/')) return false;
    final String name = text.substring(1).split(' ').first.toLowerCase();
    return client.commands.containsKey(name);
  }

  // Room.sendTextEvent without commands, with the app's markdown.
  Future<String?> sendMarkdownTextEvent(
    String message, {
    Map<String, Object?> extraContent = const {},
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    String? threadRootEventId,
    String? threadLastEventId,
  }) => sendEvent(
    {
      ...extraContent,
      ...getEventContentFromMsgText(message: message),
      'm.mentions': ?_mentionsOf(
        message,
        inReplyTo,
        extraContent
            .tryGetMap<String, Object?>('m.mentions')
            ?.tryGetList<String>('user_ids'),
      ),
    },
    txid: txid,
    inReplyTo: inReplyTo,
    editEventId: editEventId,
    threadRootEventId: threadRootEventId,
    threadLastEventId: threadLastEventId,
  );

  Map<String, Object>? _mentionsOf(
    String message,
    Event? inReplyTo,
    List<String>? alsoMentioned,
  ) {
    final List<String> tokens = [
      for (final String text in message.split('@').skip(1))
        text.startsWith('[')
            ? '@${text.split(']').first}]'
            : '@${text.split(RegExp(r'\s+')).first}',
    ];
    final bool mentionsRoom = tokens.remove('@room');
    final List<String> userIds =
        tokens
            .map(
              (token) =>
                  token.isValidMatrixIdStrict() ? token : getMention(token),
            )
            .nonNulls
            .toSet()
            .toList()
          ..remove(client.userID);
    if (inReplyTo != null) userIds.add(inReplyTo.senderId);
    for (final String userId in alsoMentioned ?? const []) {
      if (!userIds.contains(userId)) userIds.add(userId);
    }
    if (!mentionsRoom && userIds.isEmpty) return null;
    return {
      if (mentionsRoom) 'room': true,
      if (userIds.isNotEmpty) 'user_ids': userIds,
    };
  }
}
