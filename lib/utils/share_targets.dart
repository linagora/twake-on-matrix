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
/// activity, none quiet for more than 30 days, at most 5.
List<ShareTarget> pickShareTargets(Iterable<Client> clients, DateTime now) {
  final candidates = <(Client, Room)>[
    for (final client in clients)
      for (final room in client.acceptedRooms)
        if (room.membership == Membership.join &&
            now.difference(room.realLatestEventTime) <= _maxQuiet)
          (client, room),
  ];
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

String shareTargetId(ShareTarget target) => '${target.roomId} ${target.userId}';

/// Android gives "<roomId> <userId>", iOS a bare room id.
({String roomId, String? userId})? parseShareTargetId(String? raw) {
  final parts = raw?.trim().split(RegExp(r'\s+'));
  if (parts == null || !parts.first.startsWith('!')) return null;
  return (roomId: parts.first, userId: parts.length > 1 ? parts[1] : null);
}
