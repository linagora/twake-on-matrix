import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';

extension MessageContextMenuDriveEntry on List<MessageContextMenuAction> {
  List<MessageContextMenuAction> withSaveToDrive(bool canSave) {
    if (!canSave) return this;
    final deleteAt = indexOf(MessageContextMenuAction.delete);
    return [...this]..insert(
      deleteAt < 0 ? length : deleteAt,
      MessageContextMenuAction.saveToDrive,
    );
  }
}
