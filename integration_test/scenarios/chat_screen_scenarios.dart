import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/list_item/twake_list_item.dart';
import 'package:matrix/matrix.dart';
import 'package:patrol/patrol.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/pages/chat/chat_report_message_additional_reason_dialog.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/reply_content.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_list.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar_style.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/pages/chat_search/chat_search_view.dart';
import 'package:twake_chat/widgets/matrix.dart' as twake;
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';

import '../base/base_test_scenario.dart';
import '../base/api_login_helper.dart';
import '../base/mobile_group_fixture.dart';
import '../base/throwaway_group.dart';
import '../base/throwaway_room.dart';
import '../robots/chat_group_detail_robot.dart';
import '../robots/chat_list_robot.dart';

int _uid() => DateTime.now().microsecondsSinceEpoch;

/// Swipe a message to quote it in the composer, then send the reply.
class SwipeToReplyScenario extends BaseTestScenario {
  SwipeToReplyScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() async {
    await openMobileGroupFixture(this);
    final chat = ChatGroupDetailRobot($);
    final original = 'swipe original ${_uid()}';
    final reply = 'swipe reply ${_uid()}';

    await chat.sendMessage(original);
    await chat.swipeToReply(original);
    await chat.sendMessage(reply);

    await chat.expectReplyTo(reply: reply, original: original);
    await chat.waitUntilAbsent($, chat.composerReplyPreview(original));
  }
}

/// Typing `@` lists every other member of the room, then `@room`; a prefix
/// narrows the list and picking a member inserts the mention.
class MentionSuggestionsScenario extends BaseTestScenario {
  MentionSuggestionsScenario(super.$, super.robots);

  static const _groupId = String.fromEnvironment('GroupID');

  @override
  Future<void> runTestLogic() async {
    final (room, others) = await _groupWithMembers();
    await robots.chatListRobot().openSearchScreen();
    final opened = await robots.searchViewRobot().searchAndOpenRoom(
      room.getLocalizedDisplayname(),
    );
    if (!opened) {
      throw Exception('Room "${room.getLocalizedDisplayname()}" not found.');
    }

    final chat = ChatGroupDetailRobot($);
    await chat.scrollToLiveBottom();
    final field = await chat.getInputTextField();
    TextField composer() => $.tester.widget<TextField>(field);
    await field.tap();
    // Patrol unfocuses the field after typing by default, which closes the
    // suggestions.
    await field.enterText('@', hideKeyboard: false);
    final list = $(FocusSuggestionList);
    await $.waitUntilVisible(list, timeout: const Duration(seconds: 15));

    final suggestions = $.tester
        .widget<InputBar>(find.byType(InputBar))
        .focusSuggestionController
        .suggestions;
    expect(
      $.tester.widget<FocusSuggestionList>(list).items.length,
      suggestions.length,
    );
    expect(
      suggestions.where((s) => s['type'] == 'user').map((s) => s['mxid']),
      unorderedEquals(others.map((m) => m.id)),
      reason: 'The suggestion list must hold every other member.',
    );
    // We created the group, so we may notify everyone and @room is offered.
    expect(suggestions.map((s) => s['type']), [
      ...others.map((_) => 'user'),
      'room_mention',
    ], reason: '@room must follow the members.');
    final scrollable = find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first;
    for (final member in others) {
      await $.tester.scrollUntilVisible(
        _suggestion(member.id),
        InputBarStyle.suggestionSize,
        scrollable: scrollable,
      );
    }

    final picked = others.last;
    final prefix = '@${picked.id.substring(1).split(':').first}';
    await field.enterText(prefix, hideKeyboard: false);
    await $.waitUntilExists(
      $(_suggestion(picked.id)),
      timeout: const Duration(seconds: 15),
    );
    for (final member in others.where((m) => m.id != picked.id)) {
      await chat.waitUntilAbsent($, $(_suggestion(member.id)));
    }

    await $.tester.tap(_suggestion(picked.id));
    await $.pumpAndTrySettle();
    expect(composer().controller!.text.trim(), picked.mention);

    await field.enterText('');
  }

  Finder _suggestion(String matrixId) => find.ancestor(
    of: find.text(matrixId),
    matching: find.byType(SuggestionTile),
  );

  /// The provisioned group, which holds at least two members besides us.
  Future<(Room, List<User>)> _groupWithMembers() async {
    if (_groupId.isEmpty) {
      throw StateError('Missing required --dart-define=GroupID');
    }
    final client = await _loadedClient();
    final room = await _waitForRoom(client);
    return (room, await _otherMembers(room, client.userID));
  }

  Future<Client> _loadedClient() async {
    await $(ChatList).waitUntilVisible(timeout: const Duration(seconds: 60));
    final context = $.tester.element(find.byType(Scaffold).first);
    final client = twake.Matrix.of(context).client;
    await client.roomsLoading;
    return client;
  }

  Future<Room> _waitForRoom(Client client) async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    var room = client.getRoomById(_groupId);
    while (room == null && DateTime.now().isBefore(deadline)) {
      await $.pump(const Duration(milliseconds: 500));
      room = client.getRoomById(_groupId);
    }
    if (room == null) throw StateError('Room $_groupId is not loaded.');
    return room;
  }

  Future<List<User>> _otherMembers(Room room, String? selfId) async {
    final joined = await room.requestParticipants([Membership.join]);
    final others = joined.where((member) => member.id != selfId).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (others.length < 2) {
      throw StateError('Room $_groupId needs two members besides us.');
    }
    return others;
  }
}

/// Searching a word inside a chat lists every message containing it, and
/// only those.
class SearchAllRelatedMessagesScenario extends BaseTestScenario {
  SearchAllRelatedMessagesScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() async {
    await openMobileGroupFixture(this);
    final chat = ChatGroupDetailRobot($);
    final keyword = 'needle${_uid()}';
    final related = ['$keyword alpha', '$keyword beta', '$keyword gamma'];
    final unrelated = 'haystack ${_uid()} delta';

    for (final message in [...related, unrelated]) {
      await chat.sendMessage(message);
      await $.waitUntilExists(
        await chat.getText(message),
        timeout: const Duration(seconds: 60),
      );
    }

    await chat.getSearchIcon().first.tap();
    final searchView = $(ChatSearchView);
    await $.waitUntilVisible(searchView);
    await chat.typeSlowlyWithPatrol($, searchView.$(TextField), keyword);

    final results = searchView.$(TwakeListItem);
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (results.evaluate().length < related.length &&
        DateTime.now().isBefore(deadline)) {
      await $.pump(const Duration(milliseconds: 500));
    }
    await chat.waitUntilAbsent(
      $,
      searchView.$(CenterLoadingIndicator),
      timeout: const Duration(seconds: 30),
    );

    expect(results.evaluate().length, related.length);
    for (final message in related) {
      expect(
        results.containing(find.textContaining(message, findRichText: true)),
        findsOneWidget,
      );
    }
    expect(
      searchView.$(find.textContaining('delta', findRichText: true)),
      findsNothing,
    );
  }
}

/// A draft typed in the composer is still there after leaving the chat and
/// opening it again.
class DraftKeptScenario extends BaseTestScenario {
  DraftKeptScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayRoom(
    this,
    titlePrefix: 'Draft',
    body: (room) async {
      final list = ChatListRobot($);
      final chat = ChatGroupDetailRobot($);
      final draft = 'draft ${_uid()}';

      await list.openChatByTitle(room.name);
      await chat.inputMessage(draft);
      // The composer stores the draft 500 ms after the last keystroke.
      await $.pump(const Duration(seconds: 1));
      await chat.clickOnBackIcon();

      await list.openChatByTitle(room.name);
      final field = await chat.getInputTextField();
      await $.waitUntilVisible(field);
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      String text() => $.tester.widget<TextField>(field).controller!.text;
      while (text() != draft && DateTime.now().isBefore(deadline)) {
        await $.pump(const Duration(milliseconds: 300));
      }
      expect(text(), draft, reason: 'The draft was not restored');
    },
  );
}

/// Tapping the quote of a reply jumps to the quoted message, far up a
/// timeline the chat did not load yet.
class JumpToRepliedMessageScenario extends BaseTestScenario {
  JumpToRepliedMessageScenario(super.$, super.robots);

  static const _fillers = 60;

  @override
  Future<void> runTestLogic() => runInThrowawayRoom(
    this,
    titlePrefix: 'Jump',
    body: (room) async {
      final chat = ChatGroupDetailRobot($);
      final original = 'jump original ${_uid()}';
      final reply = 'jump reply ${_uid()}';

      final originalId = (await room.sendTextEvent(original))!;
      for (var i = 0; i < _fillers; i++) {
        await room.sendTextEvent('filler $i');
      }
      final quoted = await room.getEventById(originalId);
      await room.sendTextEvent(reply, inReplyTo: quoted);

      await ChatListRobot($).openChatByTitle(room.name);
      await chat.expectReplyTo(reply: reply, original: original);
      final originalBubble = $(
        find.byWidgetPredicate(
          (widget) => widget is Message && widget.event.eventId == originalId,
        ),
      );
      expect(
        originalBubble.visible,
        isFalse,
        reason: 'The quoted message must start off screen',
      );

      await $(Message)
          .containing(find.textContaining(reply, findRichText: true))
          .$(ReplyContent)
          .tap();
      await $.waitUntilVisible(
        originalBubble,
        timeout: const Duration(seconds: 30),
      );
    },
  );
}

/// Open a chat with more unread messages than fit on screen: it opens on the
/// first one, and the scroll-down button brings the latest into view.
class OpenOnFirstUnreadScenario extends BaseTestScenario {
  OpenOnFirstUnreadScenario(super.$, super.robots);

  static const _unread = 30;

  @override
  Future<void> runTestLogic() => runInThrowawayRoom(
    this,
    titlePrefix: 'First unread',
    withReceiver: true,
    body: (room) async {
      final run = _uid();
      final readId = (await room.sendTextEvent('read up to here $run'))!;
      await room.setReadMarker(readId, mRead: readId);
      await waitForSync(this, () => room.fullyRead == readId, 'the marker');
      final unread = [for (var i = 1; i <= _unread; i++) 'unread $i of $run'];
      await sendMessagesAsReceiver(messages: unread, roomId: room.id);
      await waitForSync(
        this,
        () => room.lastEvent?.body == unread.last,
        'the last unread message',
      );

      await ChatListRobot($).openChatByTitle(room.name);
      final first = _bubble(unread.first);
      final latest = _bubble(unread.last);
      await $.waitUntilVisible(first, timeout: const Duration(seconds: 30));
      expect(
        latest.visible,
        isFalse,
        reason: 'The chat must open on the first unread message',
      );

      await $(FloatingActionButton).tap();
      await $.waitUntilVisible(latest, timeout: const Duration(seconds: 30));
    },
  );

  PatrolFinder _bubble(String text) =>
      $(Message).containing(find.textContaining(text, findRichText: true));
}

/// Report a message of someone else with the reason "Other" and a comment.
class ReportMessageScenario extends BaseTestScenario {
  ReportMessageScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayRoom(
    this,
    titlePrefix: 'Report',
    withReceiver: true,
    body: (room) async {
      final chat = ChatGroupDetailRobot($);
      final message = 'report me ${_uid()}';
      await sendMessageAsReceiver(message: message, roomId: room.id);
      await waitForSync(
        this,
        () => room.lastEvent?.body == message,
        'the message to report',
      );

      await ChatListRobot($).openChatByTitle(room.name);
      await chat.openPullDownMenu(message);
      await $(PullDownMenuItem).containing(find.text('Report')).tap();
      await $('Other').tap();
      await $(
        ChatReportMessageAdditionalReasonDialog,
      ).$(TextField).enterText('Patrol report');
      await $('Send Report').tap();
      await $.waitUntilVisible(
        $('The content has been reported to the server admins'),
        timeout: const Duration(seconds: 30),
      );
    },
  );
}
