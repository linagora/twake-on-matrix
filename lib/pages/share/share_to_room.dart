import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/event/twake_event_types.dart';
import 'package:twake_chat/presentation/model/chat/chat_router_input_argument.dart';
import 'package:twake_chat/widgets/matrix.dart';

/// Hands what was shared to [room]: a text goes out at once, files go to the
/// room, which uploads them when it opens. Returns the route of the room to
/// open, or null when there is nothing to share.
RoomRoute? shareToRoom(Room room, MatrixState matrix) {
  final shareContentList = matrix.shareContentList;
  final shareContent = matrix.shareContent;
  Logs().d('shareToRoom() shareContent: $shareContent');
  Logs().d('shareToRoom() shareContentList: $shareContentList');
  if (shareContentList.isNotEmpty) {
    final allFiles = shareContentList.every(
      (content) =>
          content?.tryGet<String>('msgtype') ==
          TwakeEventTypes.shareFileEventType,
    );
    if (!allFiles) return null;
    final fileList = shareContentList
        .map((content) => content?.tryGet<MatrixFile>('file'))
        .toList();
    matrix.clearShareContentList();
    return RoomRoute(
      roomid: room.id,
      $extra: ChatRouterInputArgument(
        type: ChatRouterInputArgumentType.share,
        data: fileList,
      ),
    );
  }
  if (shareContent == null) return null;
  room.sendEvent(shareContent);
  return RoomRoute(roomid: room.id);
}
