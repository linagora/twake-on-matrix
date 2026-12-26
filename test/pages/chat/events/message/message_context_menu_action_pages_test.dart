import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';

void main() {
  test('the second page puts Report last, just before Delete', () {
    final pages = MessageContextMenuAction.pagesOf(const [
      MessageContextMenuAction.reply,
      MessageContextMenuAction.copyLink,
      MessageContextMenuAction.report,
      MessageContextMenuAction.edit,
      MessageContextMenuAction.editHistory,
      MessageContextMenuAction.select,
      MessageContextMenuAction.pin,
      MessageContextMenuAction.delete,
    ]);

    expect(pages.last, const [
      MessageContextMenuAction.copyLink,
      MessageContextMenuAction.editHistory,
      MessageContextMenuAction.select,
      MessageContextMenuAction.pin,
      MessageContextMenuAction.report,
      MessageContextMenuAction.delete,
    ]);
  });

  test('Seen by goes to the second page, after Pin', () {
    final pages = MessageContextMenuAction.pagesOf(const [
      MessageContextMenuAction.reply,
      MessageContextMenuAction.pin,
      MessageContextMenuAction.seenBy,
      MessageContextMenuAction.delete,
    ]);

    expect(pages.first, const [
      MessageContextMenuAction.reply,
      MessageContextMenuAction.delete,
    ]);
    expect(pages.last, const [
      MessageContextMenuAction.pin,
      MessageContextMenuAction.seenBy,
      MessageContextMenuAction.delete,
    ]);
  });

  test('Move to thread sits on the second page', () {
    final pages = MessageContextMenuAction.pagesOf(const [
      MessageContextMenuAction.reply,
      MessageContextMenuAction.startThread,
      MessageContextMenuAction.moveToThread,
      MessageContextMenuAction.delete,
    ]);

    expect(pages, const [
      [
        MessageContextMenuAction.reply,
        MessageContextMenuAction.startThread,
        MessageContextMenuAction.delete,
      ],
      [MessageContextMenuAction.moveToThread, MessageContextMenuAction.delete],
    ]);
  });

  test('a menu without Report keeps the second page order', () {
    final pages = MessageContextMenuAction.pagesOf(const [
      MessageContextMenuAction.reply,
      MessageContextMenuAction.copyLink,
      MessageContextMenuAction.pin,
      MessageContextMenuAction.delete,
    ]);

    expect(pages.last, const [
      MessageContextMenuAction.copyLink,
      MessageContextMenuAction.pin,
      MessageContextMenuAction.delete,
    ]);
  });

  for (final save in [
    MessageContextMenuAction.saveToGallery,
    MessageContextMenuAction.saveToDownload,
  ]) {
    test('${save.name} stays on the first page', () {
      final pages = MessageContextMenuAction.pagesOf([
        MessageContextMenuAction.reply,
        MessageContextMenuAction.forward,
        save,
        MessageContextMenuAction.copy,
        MessageContextMenuAction.pin,
        MessageContextMenuAction.delete,
      ]);

      expect(pages, [
        [
          MessageContextMenuAction.reply,
          MessageContextMenuAction.forward,
          save,
          MessageContextMenuAction.copy,
          MessageContextMenuAction.delete,
        ],
        [MessageContextMenuAction.pin, MessageContextMenuAction.delete],
      ]);
    });
  }
}
