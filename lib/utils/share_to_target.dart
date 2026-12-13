import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/event/twake_event_types.dart';
import 'package:twake_chat/presentation/model/chat/chat_router_input_argument.dart';
import 'package:twake_chat/utils/share_targets.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';

/// What the user shares: a text event content, or the files to upload. Each
/// share carries its own, so two shares never mix.
class PendingShare {
  const PendingShare({this.content, this.files = const []});

  final Map<String, dynamic>? content;
  final List<Map<String, dynamic>?> files;
}

/// Hands [share] to [room]: a text goes out at once, files go to the room,
/// which uploads them when it opens. Returns the route of the room to open,
/// or null when there is nothing to share.
RoomRoute? shareToRoom(Room room, PendingShare share) {
  Logs().d('shareToRoom() content: ${share.content} files: ${share.files}');
  if (share.files.isNotEmpty) {
    final allFiles = share.files.every(
      (content) =>
          content?.tryGet<String>('msgtype') ==
          TwakeEventTypes.shareFileEventType,
    );
    if (!allFiles) return null;
    return RoomRoute(
      roomid: room.id,
      $extra: ChatRouterInputArgument(
        type: ChatRouterInputArgumentType.share,
        data: share.files
            .map((content) => content?.tryGet<MatrixFile>('file'))
            .toList(),
      ),
    );
  }
  final content = share.content;
  if (content == null) return null;
  room.sendEvent(content);
  return RoomRoute(roomid: room.id);
}

/// [shareToRoom] for the chat picked in the share sheet, on the account it
/// belongs to. Null when nothing was sent (the account did not become the
/// active one): the caller keeps the share and opens the picker.
Future<RoomRoute?> shareToTarget({
  required ShareTargetRoom target,
  required PendingShare share,
  required Client? activeClient,
  required Future<SetActiveClientState> Function(Client) setActiveClient,
}) async {
  if (target.client != activeClient) {
    final state = await setActiveClient(target.client);
    if (!state.isSuccess) return null;
  }
  return shareToRoom(target.room, share);
}
