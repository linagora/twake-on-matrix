import 'package:collection/collection.dart';
import 'package:twake_chat/config/app_constants.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_room_list_extension.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:matrix/matrix.dart';

extension ClientExtension on Client {
  static const int newerChat = -1;

  static const int olderChat = 1;

  int chatListItemComparator(Room room1, Room room2) {
    if (room1.isFavourite ^ room2.isFavourite) {
      return room1.isFavourite ? newerChat : olderChat;
    }
    return room2.realLatestEventTime.compareTo(room1.realLatestEventTime);
  }

  /// Synced with `includeLeave`, [rooms] also holds left rooms; use this where
  /// only rooms the user is in or invited to should show up.
  List<Room> get joinedOrInvitedRooms => rooms
      .where(
        (room) =>
            room.membership == Membership.join ||
            room.membership == Membership.invite,
      )
      .toList();

  /// The rooms a message can go to, most recent first: spaces hold no
  /// conversation, an invitation is not accepted yet and a direct chat the
  /// other person left has nobody to read it.
  List<Room> get acceptedRooms => listedRooms
      .where(
        (room) =>
            !room.isSpace && !room.isInvitation && !room.isAbandonedDMRoom,
      )
      .sorted(chatListItemComparator)
      .toList();

  /// Null when there is no direct chat with [userId] or the other person
  /// left it: a new chat starts as a draft.
  String? directChatToOpen(String userId) {
    final roomId = getDirectChatFromUserId(userId);
    if (roomId == null) return null;
    if (getRoomById(roomId)?.isAbandonedDMRoom == true) return null;
    return roomId;
  }

  String mxid(BuildContext context) => userID ?? L10n.of(context)!.user;

  String? get pusherNotificationClientIdentifier => userID?.sha256Hash;

  Stream get ignoredUsersStream {
    return onSync.stream.where(
      (syncUpdate) =>
          syncUpdate.accountData?.any(
            (accountData) => accountData.type == 'm.ignored_user_list',
          ) ??
          false,
    );
  }

  String get personalInviteUrl {
    const domain = AppConstants.appLinkUniversalLinkDomain;
    const fallbackUrl = 'https://sign-up.twake.app';
    return userID == null
        ? 'https://$domain/chat?fallback=$fallbackUrl'
        : 'https://$domain/chat/${Uri.encodeComponent(userID!)}?fallback=$fallbackUrl';
  }
}
