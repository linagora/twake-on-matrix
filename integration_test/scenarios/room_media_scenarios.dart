import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/manager/storage_directory_manager.dart';

import '../base/api_login_helper.dart';
import '../base/base_test_scenario.dart';
import '../base/media_fixture.dart';
import '../base/throwaway_group.dart';
import '../robots/group_information_robot.dart';

const _member = String.fromEnvironment('MemberMatrixID');

/// An image and a PDF are in the group: the Media tab shows the image only,
/// and opens it in the viewer.
class RoomMediaTabOpenImageScenario extends BaseTestScenario {
  RoomMediaTabOpenImageScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() async {
    late final String imageId;
    late final String pdfId;
    await runInThrowawayGroup(
      this,
      titlePrefix: 'Media tab',
      invite: const [_member],
      prepare: (room) async {
        imageId = await _sendFile(room, MessageTypes.Image, _image());
        pdfId = await _sendFile(room, MessageTypes.File, _pdf());
      },
      body: (room) async {
        final groupInfo = GroupInformationRobot($);
        await groupInfo.openMediaTab();
        await groupInfo.mediaItem(imageId).waitUntilVisible();
        expect(groupInfo.mediaItem(pdfId).exists, isFalse);

        await groupInfo.openMediaInViewer(imageId);
      },
    );
  }
}

/// An image and a PDF are in the group: the Files tab lists the PDF only,
/// and a tap downloads it to the app downloads.
class RoomFilesTabDownloadScenario extends BaseTestScenario {
  RoomFilesTabDownloadScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() async {
    final pdf = _pdf();
    late final String imageId;
    late final String pdfId;
    await runInThrowawayGroup(
      this,
      titlePrefix: 'Files tab',
      invite: const [_member],
      prepare: (room) async {
        imageId = await _sendFile(room, MessageTypes.Image, _image());
        pdfId = await _sendFile(room, MessageTypes.File, pdf);
      },
      body: (room) async {
        final groupInfo = GroupInformationRobot($);
        await groupInfo.openFilesTab();
        await groupInfo.fileItem(pdfId).waitUntilVisible();
        expect(groupInfo.fileItem(imageId).exists, isFalse);

        await groupInfo.downloadFile(pdfId);
        final path = await StorageDirectoryManager.instance
            .getFilePathInAppDownloads(eventId: pdfId, fileName: pdf.name);
        expect(await File(path).length(), pdf.bytes.length);
      },
    );
  }
}

ReceiverMediaFile _image() =>
    imageFixture('image-${DateTime.now().microsecondsSinceEpoch}.png');

ReceiverMediaFile _pdf() =>
    pdfFixture('file-${DateTime.now().microsecondsSinceEpoch}.pdf');

Future<String> _sendFile(
  Room room,
  String msgtype,
  ReceiverMediaFile file,
) async {
  final client = room.client;
  final url = await client.uploadContent(
    file.bytes,
    filename: file.name,
    contentType: file.mimeType,
  );
  return client.sendMessage(
    room.id,
    EventTypes.Message,
    client.generateUniqueTransactionId(),
    {
      'msgtype': msgtype,
      'body': file.name,
      'filename': file.name,
      'url': url.toString(),
      'info': {
        'mimetype': file.mimeType,
        'size': file.bytes.length,
        ...file.info,
      },
    },
  );
}
