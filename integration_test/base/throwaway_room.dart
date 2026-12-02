import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/widgets/matrix.dart' as twake;

import 'base_test_scenario.dart';

const _timeout = Duration(seconds: 30);

/// Runs [body] in a private room made for the test, with no one else in it,
/// shown in the chat list but not opened. Whatever happens, the push rule
/// and the unread mark are reset, then the room is left and forgotten.
Future<void> runInThrowawayRoom(
  BaseTestScenario scenario, {
  required String titlePrefix,
  required Future<void> Function(Room room) body,
}) async {
  final $ = scenario.$;
  await $(ChatList).waitUntilVisible(timeout: const Duration(seconds: 60));
  final client = twake.Matrix.of(
    $.tester.element(find.byType(Scaffold).first),
  ).client;
  final roomId = await client.createRoom(
    name: '$titlePrefix ${DateTime.now().millisecondsSinceEpoch}',
    preset: CreateRoomPreset.privateChat,
  );
  var passed = false;
  try {
    await body(await _waitForRoom(scenario, client, roomId));
    passed = true;
  } finally {
    final cleanupErrors = <(Object, StackTrace)>[];
    Future<void> attempt(Future<void> Function() step) async {
      try {
        await step();
      } catch (error, stackTrace) {
        cleanupErrors.add((error, stackTrace));
      }
    }

    final room = client.getRoomById(roomId);
    if (room != null) {
      if (room.pushRuleState != PushRuleState.notify) {
        await attempt(() => room.setPushRuleState(PushRuleState.notify));
      }
      if (room.markedUnread) await attempt(() => room.markUnread(false));
    }
    await attempt(() => client.leaveRoom(roomId));
    await attempt(() => client.forgetRoom(roomId));
    if (cleanupErrors.isNotEmpty) {
      final (error, stackTrace) = cleanupErrors.first;
      // A failed test keeps its own error: a cleanup one would hide it.
      if (passed) Error.throwWithStackTrace(error, stackTrace);
      Logs().w('Cleanup of $roomId failed', error, stackTrace);
    }
  }
}

Future<Room> _waitForRoom(
  BaseTestScenario scenario,
  Client client,
  String roomId,
) async {
  final deadline = DateTime.now().add(_timeout);
  while (DateTime.now().isBefore(deadline)) {
    final room = client.getRoomById(roomId);
    if (room != null && room.name.isNotEmpty) return room;
    await scenario.$.pump(const Duration(milliseconds: 500));
  }
  throw StateError('Room $roomId did not reach the client.');
}
