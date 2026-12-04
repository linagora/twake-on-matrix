import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/widgets/matrix.dart' as twake;

import '../base/base_test_scenario.dart';
import '../base/media_fixture.dart';
import '../base/share_intent_fixture.dart';
import '../robots/chat_group_detail_robot.dart';
import '../robots/share_robot.dart';

int _uid() => DateTime.now().microsecondsSinceEpoch;

/// Text shared from another app is sent to the chat picked on the share
/// screen, which then opens.
class ShareTextScenario extends BaseTestScenario {
  ShareTextScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() async {
    final text = 'shared text ${_uid()}';
    await _shareIntoNewChat(
      this,
      media: [sharedText(text)],
      verify: (client, roomId) async {
        final bubble = await ChatGroupDetailRobot($).getText(text);
        await bubble.waitUntilVisible();
        final sent = await _waitForMessages(this, client, roomId, 1);
        expect(sent.single.content['msgtype'], MessageTypes.Text);
        expect(sent.single.content['body'], text);
      },
    );
  }
}

/// An image shared from another app is uploaded to the picked chat.
class ShareOneFileScenario extends BaseTestScenario {
  ShareOneFileScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() async {
    final image = imageFixture('shared-image-${_uid()}.png');
    await _shareIntoNewChat(
      this,
      media: [await sharedFile(image, SharedMediaType.image)],
      verify: (client, roomId) async {
        final sent = await _waitForMessages(this, client, roomId, 1);
        expect(sent.single.content['msgtype'], MessageTypes.Image);
        expect(sent.single.content['filename'], image.name);
      },
    );
  }
}

/// Several files shared at once are all uploaded to the picked chat.
class ShareSeveralFilesScenario extends BaseTestScenario {
  ShareSeveralFilesScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() async {
    final image = imageFixture('shared-image-${_uid()}.png');
    final pdf = pdfFixture('shared-file-${_uid()}.pdf');
    await _shareIntoNewChat(
      this,
      media: [
        await sharedFile(image, SharedMediaType.image),
        await sharedFile(pdf, SharedMediaType.file),
      ],
      verify: (client, roomId) async {
        final sent = await _waitForMessages(this, client, roomId, 2);
        expect(
          {
            for (final event in sent)
              event.content['filename']: event.content['msgtype'],
          },
          {image.name: MessageTypes.Image, pdf.name: MessageTypes.File},
        );
      },
    );
  }
}

/// Creates a chat, shares [media] into the app, picks that chat on the share
/// screen and sends, then runs [verify] in the opened chat. The chat is left
/// afterwards.
Future<void> _shareIntoNewChat(
  BaseTestScenario scenario, {
  required List<SharedMediaFile> media,
  required Future<void> Function(Client client, String roomId) verify,
}) async {
  final $ = scenario.$;
  await $(ChatList).waitUntilVisible(timeout: const Duration(seconds: 60));
  final client = twake.Matrix.of(
    $.tester.element(find.byType(Scaffold).first),
  ).client;
  final title = 'Share target ${_uid()}';
  final roomId = await client.createRoom(
    name: title,
    preset: CreateRoomPreset.privateChat,
  );
  try {
    await _waitFor(scenario, () => client.getRoomById(roomId) != null);
    await shareIntoApp(scenario, media);

    final share = ShareRobot($);
    await share.waitForShareScreen();
    await share.searchChat(title);
    await share.selectChat(title);
    await share.send();
    await share.waitForOpenedChat(title);

    await verify(client, roomId);
  } finally {
    await client.leaveRoom(roomId);
  }
}

/// The last [count] messages of the room, read back from the server once
/// they are all there.
Future<List<MatrixEvent>> _waitForMessages(
  BaseTestScenario scenario,
  Client client,
  String roomId,
  int count,
) async {
  late List<MatrixEvent> messages;
  await _waitFor(scenario, () async {
    final response = await client.getRoomEvents(roomId, Direction.b, limit: 20);
    messages = response.chunk
        .where(
          (event) =>
              event.type == EventTypes.Message &&
              event.senderId == client.userID,
        )
        .toList();
    return messages.length >= count;
  });
  expect(messages, hasLength(count));
  return messages;
}

Future<void> _waitFor(
  BaseTestScenario scenario,
  FutureOr<bool> Function() done,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  while (!await done()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Timed out after 60 s.');
    }
    await scenario.$.pump(const Duration(milliseconds: 500));
  }
}
