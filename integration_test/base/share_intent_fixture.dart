import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/widgets/matrix.dart' as twake;

import 'api_login_helper.dart';
import 'base_test_scenario.dart';

final _sharedMedia = StreamController<List<SharedMediaFile>>.broadcast();

/// Puts a test stream in place of the OS share sheet, which a test cannot
/// open. Must run before the app starts: the app subscribes at boot.
void mockShareIntents() => ReceiveSharingIntent.setMockValues(
  initialMedia: const [],
  mediaStream: _sharedMedia.stream,
);

SharedMediaFile sharedText(String text) =>
    SharedMediaFile(path: text, type: SharedMediaType.text);

/// Writes [file] where the plugin would have copied it and describes it the
/// way the plugin does.
Future<SharedMediaFile> sharedFile(
  ReceiverMediaFile file,
  SharedMediaType type,
) async {
  final written = await File(
    '${Directory.systemTemp.path}/${file.name}',
  ).writeAsBytes(file.bytes);
  return SharedMediaFile(
    path: written.path,
    type: type,
    mimeType: file.mimeType,
  );
}

/// Delivers [media] as the share intent would, once the first sync is done:
/// before it, the app would only cache the intent until the next launch.
Future<void> shareIntoApp(
  BaseTestScenario scenario,
  List<SharedMediaFile> media,
) async {
  final $ = scenario.$;
  await $(ChatList).waitUntilVisible(timeout: const Duration(seconds: 60));
  final matrix = twake.Matrix.of($.tester.element(find.byType(Scaffold).first));
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  while (!matrix.waitForFirstSync) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('The first sync did not finish.');
    }
    await $.pump(const Duration(milliseconds: 500));
  }
  _sharedMedia.add(media);
}
