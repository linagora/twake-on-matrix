import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/deleted_chats/entities/deleted_chat.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';

const deletedChatsAccountDataType = 'app.twake.chat.deleted_chats';

extension DeletedChatClientExtension on Client {
  DeletedChat? deletedChatOf(String roomId) =>
      switch (accountData[deletedChatsAccountDataType]?.content[roomId]) {
        {'before_ts': final num beforeTs} when beforeTs.isFinite => DeletedChat(
          beforeTs: beforeTs.toInt(),
        ),
        _ => null,
      };

  bool hidesDeletedChat(Room room) =>
      room.membership == Membership.join &&
      (room.lastEvent?.status.isSynced ?? true) &&
      (deletedChatOf(room.id)?.hides(room.realLatestEventTime) ?? false);
}

extension DeletedChatEventExtension on Event {
  bool get isDeletedByUser =>
      status.isSynced &&
      (room.client.deletedChatOf(room.id)?.hides(originServerTs) ?? false);
}

extension DeletedChatPreviewExtension on RoomPreviewResult {
  Future<RoomPreviewResult> withoutDeleted() async {
    final preview = this;
    if (preview is! RoomPreviewFound) return preview;
    final event = preview.event;
    if (event.room.client.deletedChatOf(event.room.id) == null) return preview;
    try {
      final original = event.relationshipType == RelationshipTypes.edit
          ? await event.room.getEventById(event.relationshipEventId!)
          : null;
      return (original ?? event).isDeletedByUser
          ? const RoomPreviewEmpty()
          : preview;
    } on Exception catch (e, s) {
      Logs().w('Unable to date the preview of a deleted chat', e, s);
      return const RoomPreviewUnavailable();
    }
  }
}

extension DeletedChatSyncExtension on SyncUpdate {
  bool get changesDeletedChats =>
      accountData?.any((data) => data.type == deletedChatsAccountDataType) ??
      false;
}
