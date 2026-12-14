import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';

/// A chat offered as a direct target of the system share sheet.
class ShareTarget {
  const ShareTarget({
    required this.roomId,
    required this.userId,
    required this.name,
    this.avatarUrl,
  });

  final String roomId;
  final String? userId;
  final String name;
  final Uri? avatarUrl;
}

const _maxTargets = 5;
const _maxQuiet = Duration(days: 30);

/// The recent chats of every account: favourites first, then by last
/// activity, none quiet for more than 30 days, at most 5. Only chats the user
/// can post in, each once: a chat of two accounts goes to [activeClient].
List<ShareTarget> pickShareTargets(
  Iterable<Client> clients,
  DateTime now, {
  Client? activeClient,
}) {
  final byRoomId = <String, (Client, Room)>{};
  for (final client in [
    ...clients.where((client) => client == activeClient),
    ...clients.where((client) => client != activeClient),
  ]) {
    for (final room in client.acceptedRooms) {
      if (room.canPostMessages &&
          now.difference(room.realLatestEventTime) <= _maxQuiet) {
        byRoomId.putIfAbsent(room.id, () => (client, room));
      }
    }
  }
  final candidates = byRoomId.values.toList();
  candidates.sort((a, b) {
    if (a.$2.isFavourite != b.$2.isFavourite) {
      return a.$2.isFavourite ? -1 : 1;
    }
    return b.$2.realLatestEventTime.compareTo(a.$2.realLatestEventTime);
  });
  return [
    for (final (client, room) in candidates.take(_maxTargets))
      ShareTarget(
        roomId: room.id,
        userId: client.userID,
        name: room.getLocalizedDisplayname(),
        avatarUrl: room.avatar,
      ),
  ];
}

/// Whether the share sheet must be emptied rather than published to. Empty
/// targets may only mean rooms still loading: iOS cannot publish its donations
/// again, so only a logout takes them away there.
bool shouldClearShareTargets({
  required bool hasAccounts,
  required bool hasTargets,
  required bool loggedOut,
  required bool isIOS,
}) => !hasAccounts || (isIOS ? loggedOut : !hasTargets);

String shareTargetId(ShareTarget target) => '${target.roomId} ${target.userId}';

/// The ids of the chats [userId] is no longer in after [update].
List<String> leftShareTargetIds(SyncUpdate update, String? userId) => [
  for (final roomId in update.rooms?.leave?.keys ?? const <String>[])
    '$roomId $userId',
];

const _shortcutLinkPrefix = 'twake.chat://shareTarget?id=';

/// The link of a launcher shortcut (long press on the app icon), made by
/// MainActivity.kt: "twake.chat://shareTarget?id=<shareTargetId>".
bool isShortcutLink(String link) => link.startsWith(_shortcutLinkPrefix);

String? shortcutLinkTargetId(String link) =>
    isShortcutLink(link) ? Uri.tryParse(link)?.queryParameters['id'] : null;

/// "<roomId> <userId>" (Android, and iOS from the notifications donated since
/// the user id was added), or a bare room id (older iOS donations).
({String roomId, String? userId})? parseShareTargetId(String? raw) {
  final parts = raw?.trim().split(RegExp(r'\s+'));
  if (parts == null || !parts.first.startsWith('!')) return null;
  return (roomId: parts.first, userId: parts.length > 1 ? parts[1] : null);
}

typedef ShareTargetRoom = ({Client client, Room room});

/// The joined room a share sheet target points at, on the account it names,
/// or for a bare id on the active account first. Null: open the picker.
ShareTargetRoom? resolveShareTarget(
  String? rawId,
  Iterable<Client> clients,
  Client? activeClient,
) {
  final id = parseShareTargetId(rawId);
  if (id == null) return null;
  final candidates = id.userId != null
      ? clients.where((client) => client.userID == id.userId)
      : [?activeClient, ...clients];
  for (final client in candidates) {
    final room = client.getRoomById(id.roomId);
    if (room != null && room.membership == Membership.join) {
      return (client: client, room: room);
    }
  }
  return null;
}
