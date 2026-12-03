import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/widgets/matrix.dart' as twake;

import 'api_login_helper.dart';
import 'base_test_scenario.dart';
import 'mobile_group_fixture.dart';

const _timeout = Duration(seconds: 30);

/// Runs [body] in a private room made for the test, shown in the chat list
/// but not opened. With [withReceiver], the receiver has joined it; otherwise
/// no one else is in it. Whatever happens, the push rule and the unread mark
/// are reset, then everyone leaves and the room is forgotten.
Future<void> runInThrowawayRoom(
  BaseTestScenario scenario, {
  required String titlePrefix,
  required Future<void> Function(Room room) body,
  bool withReceiver = false,
}) async {
  final client = await _clientOf(scenario);
  final roomId = await client.createRoom(
    name: _title(titlePrefix),
    invite: [if (withReceiver) receiverMatrixId(client.userID)],
    preset: CreateRoomPreset.privateChat,
  );
  var passed = false;
  try {
    await _joinReceiver(roomId, withReceiver: withReceiver);
    await body(await _waitForRoom(scenario, client, roomId));
    passed = true;
  } finally {
    _report(
      roomId,
      await _cleanUp([
        ..._resetSteps(client, roomId),
        if (withReceiver) () => _leaveAsReceiver(roomId),
        () => client.leaveRoom(roomId),
        () => client.forgetRoom(roomId),
      ]),
      passed: passed,
    );
  }
}

/// Runs [body] on a private room the receiver made for the test and invited
/// the primary account to, shown in the chat list but not opened. Whatever
/// happens, both accounts leave and forget the room.
Future<void> runInReceiverInvitation(
  BaseTestScenario scenario, {
  required String titlePrefix,
  required Future<void> Function(Room room) body,
}) async {
  final client = await _clientOf(scenario);
  final created = await requestAsReceiver(
    'POST',
    ['createRoom'],
    body: {
      'name': _title(titlePrefix),
      'preset': 'private_chat',
      'invite': [client.userID],
    },
  );
  final roomId = created['room_id'] as String;
  var passed = false;
  try {
    await body(await _waitForRoom(scenario, client, roomId));
    passed = true;
  } finally {
    _report(
      roomId,
      await _cleanUp([
        if (_isIn(client, roomId)) () => client.leaveRoom(roomId),
        () => client.forgetRoom(roomId),
        () => _leaveAsReceiver(roomId),
      ]),
      passed: passed,
    );
  }
}

Future<Client> _clientOf(BaseTestScenario scenario) async {
  final $ = scenario.$;
  await $(ChatList).waitUntilVisible(timeout: const Duration(seconds: 60));
  return twake.Matrix.of($.tester.element(find.byType(Scaffold).first)).client;
}

String _title(String prefix) =>
    '$prefix ${DateTime.now().millisecondsSinceEpoch}';

Future<void> _joinReceiver(String roomId, {required bool withReceiver}) async {
  if (!withReceiver) return;
  await ensureReceiverJoined(roomId: roomId);
}

Future<void> _leaveAsReceiver(String roomId) async {
  await requestAsReceiver('POST', ['rooms', roomId, 'leave']);
  await requestAsReceiver('POST', ['rooms', roomId, 'forget']);
}

bool _isIn(Client client, String roomId) => const [
  Membership.invite,
  Membership.join,
].contains(client.getRoomById(roomId)?.membership);

typedef _Failure = (Object, StackTrace);

Future<List<_Failure>> _cleanUp(List<Future<void> Function()> steps) async {
  final failures = <_Failure>[];
  for (final step in steps) {
    try {
      await step();
    } catch (error, stackTrace) {
      failures.add((error, stackTrace));
    }
  }
  return failures;
}

List<Future<void> Function()> _resetSteps(Client client, String roomId) {
  final room = client.getRoomById(roomId);
  return [
    if (room != null && room.pushRuleState != PushRuleState.notify)
      () => room.setPushRuleState(PushRuleState.notify),
    if (room != null && room.markedUnread) () => room.markUnread(false),
  ];
}

void _report(String roomId, List<_Failure> failures, {required bool passed}) {
  if (failures.isEmpty) return;
  final (error, stackTrace) = failures.first;
  // A failed test keeps its own error: a cleanup one would hide it.
  if (passed) Error.throwWithStackTrace(error, stackTrace);
  Logs().w('Cleanup of $roomId failed', error, stackTrace);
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
