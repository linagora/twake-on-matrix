import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import '../base/base_test_scenario.dart';
import '../base/throwaway_group.dart';
import '../base/throwaway_room.dart';
import '../robots/chat_list_robot.dart';

const _timeout = Duration(seconds: 30);

/// Mute a chat from the selection bar of the chat list, then unmute it.
class MuteChatFromListScenario extends BaseTestScenario {
  MuteChatFromListScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayRoom(
    this,
    titlePrefix: 'List mute',
    body: (room) async {
      final list = ChatListRobot($);
      final title = room.name;

      await list.applySelectionAction(title, 'Mute');
      await waitForSync(
        this,
        () => room.pushRuleState != PushRuleState.notify,
        'the room to be muted',
      );
      await _pollRow(this, () => list.isChatMuted(title), 'the muted icon');

      await list.applySelectionAction(title, 'Unmute');
      await waitForSync(
        this,
        () => room.pushRuleState == PushRuleState.notify,
        'the room to be unmuted',
      );
      await _pollRow(this, () => !list.isChatMuted(title), 'no muted icon');
    },
  );
}

/// Mark a read chat unread from the selection bar of the chat list, then
/// read again.
class MarkChatUnreadFromListScenario extends BaseTestScenario {
  MarkChatUnreadFromListScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayRoom(
    this,
    titlePrefix: 'List unread',
    body: (room) async {
      final list = ChatListRobot($);
      final title = room.name;
      await _pollRow(this, () => !list.hasUnreadBadge(title), 'no badge');

      await list.applySelectionAction(title, 'Unread');
      await waitForSync(this, () => room.markedUnread, 'the unread mark');
      await _pollRow(this, () => list.hasUnreadBadge(title), 'the badge');

      await list.applySelectionAction(title, 'Read');
      await waitForSync(this, () => !room.markedUnread, 'no unread mark');
      await _pollRow(this, () => !list.hasUnreadBadge(title), 'no badge');
    },
  );
}

/// The Unread pill of the chat list keeps a chat only while it is unread;
/// All shows it again.
class UnreadFilterScenario extends BaseTestScenario {
  UnreadFilterScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayRoom(
    this,
    titlePrefix: 'Filter unread',
    body: (room) async {
      final list = ChatListRobot($);
      final row = list.getChatGroupByTitle(room.name).root;
      await room.markUnread(true);
      await waitForSync(this, () => room.markedUnread, 'the unread mark');

      await _withFilter(list, 'Unread', () async {
        await $.waitUntilVisible(row, timeout: _timeout);
        await room.markUnread(false);
        await waitForSync(this, () => !room.markedUnread, 'no unread mark');
        await list.waitUntilAbsent($, row, timeout: _timeout);
      });
      await $.waitUntilExists(row, timeout: _timeout);
    },
  );

  /// Runs [body] with the chip [label] selected, then goes back to All.
  Future<void> _withFilter(
    ChatListRobot list,
    String label,
    Future<void> Function() body,
  ) async {
    await list.selectFilter(label);
    try {
      await body();
    } finally {
      await list.selectFilter('All');
    }
  }
}

Future<void> _pollRow(
  BaseTestScenario scenario,
  bool Function() done,
  String what,
) async {
  final deadline = DateTime.now().add(_timeout);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('The chat list row never showed $what.');
    }
    await scenario.$.pump(const Duration(milliseconds: 300));
  }
}
