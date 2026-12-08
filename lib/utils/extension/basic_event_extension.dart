import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/forward/policy/forward_mark.dart';
import 'package:twake_chat/domain/media_album/policy/media_batch_stamp.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';

extension BacsicEventExtension on BasicEvent {
  Map<String, Object?> formatContentForwards() {
    final forwardContent =
        const ForwardMark().removeFrom(
            const MediaBatchStamp().withoutBatch(content),
          )
          ..remove('m.relates_to')
          ..remove('m.new_content')
          ..remove(silentContentKey);
    // Forwards are sent as m.room.message, so a sticker becomes an image.
    if (type == EventTypes.Sticker) {
      forwardContent['msgtype'] = MessageTypes.Image;
    }
    return forwardContent;
  }
}
