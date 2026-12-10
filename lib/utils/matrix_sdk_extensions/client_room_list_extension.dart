import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_stories_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/deleted_chat_extension.dart';

extension ClientRoomListExtension on Client {
  /// The rooms the room list may show: left rooms are synced too, stories
  /// have their own page.
  List<Room> get listedRooms =>
      listedRoomsWithDeleted.whereNot(hidesDeletedChat).toList();

  List<Room> get listedRoomsWithDeleted => rooms
      .where(
        (room) =>
            (room.membership == Membership.join ||
                room.membership == Membership.invite) &&
            !room.isStoryRoom,
      )
      .toList();
}
