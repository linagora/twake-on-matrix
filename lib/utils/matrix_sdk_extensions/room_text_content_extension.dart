import 'package:html_unescape/html_unescape.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/markdown.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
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

  Future<String?> sendTextEventWithContent(
    String message, {
    required Map<String, Object?> extraContent,
    required bool parseCommands,
    Event? inReplyTo,
    String? editEventId,
    String? threadRootEventId,
    String? threadLastEventId,
  }) {
    if (parseCommands || extraContent.isEmpty) {
      return sendTextEvent(
        message,
        inReplyTo: inReplyTo,
        editEventId: editEventId,
        parseCommands: parseCommands,
        threadRootEventId: threadRootEventId,
        threadLastEventId: threadLastEventId,
      );
    }
    return sendEvent(
      {...extraContent, ..._textContentOf(message, inReplyTo)},
      inReplyTo: inReplyTo,
      editEventId: editEventId,
      threadRootEventId: threadRootEventId,
      threadLastEventId: threadLastEventId,
    );
  }

  Map<String, Object?> _textContentOf(String message, Event? inReplyTo) {
    final Map<String, Object>? mentions = _mentionsOf(message, inReplyTo);
    final String html = markdown(
      message,
      getEmotePacks: () => getImagePacksFlat(ImagePackUsage.emoticon),
      getMention: getMention,
      convertLinebreaks: client.convertLinebreaksInFormatting,
      enableLatex: client.enableLatexMarkdown,
    );
    final bool isFormatted =
        HtmlUnescape().convert(html.replaceAll(RegExp(r'<br />\n?'), '\n')) !=
        message;
    return {
      'msgtype': MessageTypes.Text,
      'body': message,
      'm.mentions': ?mentions,
      if (isFormatted) ...{
        'format': 'org.matrix.custom.html',
        'formatted_body': html,
      },
    };
  }

  Map<String, Object>? _mentionsOf(String message, Event? inReplyTo) {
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
    if (!mentionsRoom && userIds.isEmpty) return null;
    return {
      if (mentionsRoom) 'room': true,
      if (userIds.isNotEmpty) 'user_ids': userIds,
    };
  }
}
