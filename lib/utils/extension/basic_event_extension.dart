import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/forward/policy/forward_mark.dart';
import 'package:twake_chat/domain/media_album/policy/media_batch_stamp.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_event_fields.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';

extension BacsicEventExtension on BasicEvent {
  static const _textMessageTypes = {
    MessageTypes.Text,
    MessageTypes.Notice,
    MessageTypes.Emote,
  };

  Map<String, Object?> formatContentForwards() {
    final forwardContent =
        const ForwardMark().removeFrom(
            const MediaBatchStamp().withoutBatch(content),
          )
          ..remove('m.relates_to')
          ..remove('m.new_content')
          ..remove(silentContentKey);
    if (content[MatrixEventFields.newContent] case final Map newContent) {
      forwardContent.remove(Meeting.contentKey);
      if (newContent[Meeting.contentKey] case final Object meeting) {
        forwardContent[Meeting.contentKey] = meeting;
        _takeTextMessageType(forwardContent, newContent['msgtype']);
      }
    }
    // Forwards are sent as m.room.message, so a sticker becomes an image.
    if (type == EventTypes.Sticker) {
      forwardContent['msgtype'] = MessageTypes.Image;
    }
    return forwardContent;
  }

  static void _takeTextMessageType(
    Map<String, Object?> forwardContent,
    Object? editedType,
  ) {
    if (_textMessageTypes.contains(forwardContent['msgtype']) &&
        _textMessageTypes.contains(editedType)) {
      forwardContent['msgtype'] = editedType;
    }
  }
}
