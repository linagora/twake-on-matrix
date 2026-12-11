import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/domain/direct_chat/entities/gone_direct_chats.dart';

abstract class DirectChatRepository {
  /// Returns the id of the joined direct chat with [contactMxId], reusing an
  /// existing one or creating it.
  ///
  /// Throws [CreateDirectChatForbiddenException] when the server forbids
  /// reading the contact's profile, and [CreateDirectChatFailedException] for
  /// any other failure.
  Future<String> createDirectChat({required String contactMxId});

  /// Whether the room [roomId] exists and is a direct chat usable with
  /// [contactMxId].
  bool isUsableDirectChat({
    required String roomId,
    required String contactMxId,
  });

  /// Returns the id of the existing direct chat with [contactMxId], or null
  /// when there is none or it is abandoned or no longer usable with them.
  String? findDirectChat({required String contactMxId});

  /// Returns the id of a joined direct chat with [contactMxId] that they
  /// left, or null when there is none.
  String? findGoneDirectChat({required String contactMxId});

  /// Invites [contactMxId] back into [roomId]; false when the server refuses,
  /// [InviteBackFailedException] when it could not be reached.
  Future<bool> inviteBack({
    required String roomId,
    required String contactMxId,
  });

  /// Whether the profile of [contactMxId] answers 404: the account is gone.
  /// Any other answer or failure is not taken as proof.
  Future<bool> isUnknownUser({required String contactMxId});

  /// Whether [contactMxId] is in the ignore list.
  bool isIgnoredUser({required String contactMxId});

  /// The direct chats the other person left.
  GoneDirectChats goneDirectChats();
}
