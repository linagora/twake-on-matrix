import 'package:flutter/widgets.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/event/twake_event_types.dart';
import 'package:twake_chat/presentation/model/chat/chat_router_input_argument.dart';
import 'package:twake_chat/utils/share_targets.dart';
import 'package:twake_chat/widgets/layouts/agruments/switch_active_account_body_args.dart';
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
  Logs().d('shareToRoom() room: ${room.id} files: ${share.files.length}');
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

/// A room to open; [switchedTo] is the account that became active for it.
typedef TargetRoute = ({RoomRoute route, Client? switchedTo});

/// The accounts of the app, and how one becomes the active one.
class ShareAccounts {
  const ShareAccounts({
    required this.clients,
    required this.activeClient,
    required this.setActiveClient,
  });

  final Iterable<Client> clients;
  final Client? activeClient;
  final Future<SetActiveClientState> Function(Client) setActiveClient;

  /// Sends [share] to the chat picked in the share sheet ([rawId]). Null when
  /// nothing was sent, the caller then opens the picker: no such chat, one the
  /// user cannot post in, the app not on its rooms, or a PIN set. The lock page
  /// only covers the app, which keeps running behind it: the picker sends
  /// nothing before the user unlocks and taps send.
  Future<TargetRoute?> shareToPickedChat({
    required String? rawId,
    required PendingShare share,
    required bool onRoomsPage,
    required Future<bool> Function() hasAppPin,
  }) async {
    if (!onRoomsPage) return null;
    final target = resolveShareTarget(rawId, clients, activeClient);
    if (target == null || !target.room.canPostMessages) return null;
    if (await hasAppPin()) return null;
    try {
      final route = await shareToTarget(
        target: target,
        share: share,
        activeClient: activeClient,
        setActiveClient: setActiveClient,
      );
      if (route == null) return null;
      return (
        route: route,
        switchedTo: target.client == activeClient ? null : target.client,
      );
    } catch (e, s) {
      Logs().e('Unable to share to the chat picked', e, s);
      return null;
    }
  }

  /// The room of a launcher shortcut ([rawId]), its account made active first.
  /// Null when the room is gone or the account did not become active.
  Future<TargetRoute?> routeOfShortcut(String? rawId) async {
    final target = resolveShareTarget(rawId, clients, activeClient);
    if (target == null) return null;
    final switches = target.client != activeClient;
    if (switches && !(await setActiveClient(target.client)).isSuccess) {
      return null;
    }
    return (
      route: RoomRoute(roomid: target.room.id),
      switchedTo: switches ? target.client : null,
    );
  }
}

/// Opens [target] with [go]. After an account switch the chat list comes
/// first, for a frame: the shell follows the new account only when it is built
/// with [SwitchActiveAccountBodyArgs], and a chat of the same room left open by
/// the other account is closed.
Future<void> openTargetRoute(
  TargetRoute target,
  void Function(String location, {Object? extra}) go,
) async {
  if (target.switchedTo != null) {
    go(
      const RoomsRoute().location,
      extra: SwitchActiveAccountBodyArgs(newActiveClient: target.switchedTo),
    );
    await WidgetsBinding.instance.endOfFrame;
  }
  go(target.route.location, extra: target.route.$extra);
}
