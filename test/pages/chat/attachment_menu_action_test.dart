import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';

void main() {
  group('AttachmentMenuAction.available', () {
    test('offers Drive when it is enabled', () {
      expect(
        AttachmentMenuAction.available(driveEnabled: true, allowsPoll: true),
        AttachmentMenuAction.values,
      );
    });

    test('hides Drive and keeps the other entries when it is off', () {
      final actions = AttachmentMenuAction.available(
        driveEnabled: false,
        allowsPoll: false,
      );

      expect(actions, isNot(contains(AttachmentMenuAction.drive)));
      expect(actions, [
        AttachmentMenuAction.gallery,
        AttachmentMenuAction.document,
        AttachmentMenuAction.camera,
      ]);
    });

    test('offers Poll only where a poll may be created', () {
      expect(
        AttachmentMenuAction.available(driveEnabled: false, allowsPoll: true),
        contains(AttachmentMenuAction.poll),
      );
      expect(
        AttachmentMenuAction.available(driveEnabled: true, allowsPoll: false),
        isNot(contains(AttachmentMenuAction.poll)),
      );
    });
  });
}
