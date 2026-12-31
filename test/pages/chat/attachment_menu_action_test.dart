import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';

void main() {
  group('AttachmentMenuAction.available', () {
    test('offers Drive and GIFs when they are enabled', () {
      expect(
        AttachmentMenuAction.available(
          driveEnabled: true,
          gifEnabled: true,
          allowsPoll: true,
          allowsTask: true,
        ),
        AttachmentMenuAction.values,
      );
    });

    test('hides Drive and keeps the other entries when it is off', () {
      final actions = AttachmentMenuAction.available(
        driveEnabled: false,
        gifEnabled: true,
        allowsPoll: false,
        allowsTask: false,
      );

      expect(actions, isNot(contains(AttachmentMenuAction.drive)));
      expect(actions, [
        AttachmentMenuAction.gallery,
        AttachmentMenuAction.gif,
        AttachmentMenuAction.document,
        AttachmentMenuAction.camera,
      ]);
    });

    test('hides GIFs when the GIF service is not offered', () {
      expect(
        AttachmentMenuAction.available(
          driveEnabled: true,
          gifEnabled: false,
          allowsPoll: false,
          allowsTask: false,
        ),
        [
          AttachmentMenuAction.gallery,
          AttachmentMenuAction.document,
          AttachmentMenuAction.camera,
          AttachmentMenuAction.drive,
        ],
      );
    });

    test('offers Poll only where a poll may be created', () {
      expect(
        AttachmentMenuAction.available(
          driveEnabled: false,
          gifEnabled: false,
          allowsPoll: true,
          allowsTask: true,
        ),
        contains(AttachmentMenuAction.poll),
      );
      expect(
        AttachmentMenuAction.available(
          driveEnabled: true,
          gifEnabled: true,
          allowsPoll: false,
          allowsTask: false,
        ),
        isNot(contains(AttachmentMenuAction.poll)),
      );
    });
  });
}
