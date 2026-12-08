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
      (deletedChatOf(room.id)?.hides(room.realLatestEventTime) ?? false);
}

extension DeletedChatEventExtension on Event {
  bool get isDeletedByUser =>
      room.client.deletedChatOf(room.id)?.hides(originServerTs) ?? false;
}

extension DeletedChatPreviewExtension on RoomPreviewResult {
  Future<RoomPreviewResult> withoutDeleted() async {
    final preview = this;
    if (preview is! RoomPreviewFound) return preview;
    final event = preview.event;
    final deleted = event.room.client.deletedChatOf(event.room.id);
    if (deleted == null) return preview;
    try {
      final original = event.relationshipType == RelationshipTypes.edit
          ? await event.room.getEventById(event.relationshipEventId!)
          : null;
      return deleted.hides((original ?? event).originServerTs)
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
