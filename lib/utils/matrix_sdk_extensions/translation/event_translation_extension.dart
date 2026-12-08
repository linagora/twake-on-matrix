import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

extension EventTranslation on Event {
  TranslatableMessage get translatableMessage => TranslatableMessage(
    eventId: eventId,
    text: calcUnlocalizedBody(hideReply: true),
    isOwn: senderId == room.client.userID,
    kind: _textKind,
  );

  MessageTextKind get _textKind {
    if (redacted ||
        type != EventTypes.Message ||
        isCallThreadRoot ||
        meeting != null) {
      return MessageTextKind.other;
    }
    return switch (messageType) {
      MessageTypes.Text => MessageTextKind.text,
      MessageTypes.Emote => MessageTextKind.emote,
      _ => MessageTextKind.other,
    };
  }
}
