import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_app_bar_title.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_title.dart';
import 'package:twake_chat/pages/forward/recent_chat_list.dart';
import 'package:twake_chat/pages/share/share_view.dart';
import 'package:twake_chat/widgets/app_bars/searchable_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_action.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

import '../base/core_robot.dart';

/// The "Select chat" screen the share intent opens.
class ShareRobot extends CoreRobot {
  ShareRobot(super.$);

  L10n get _l10n => L10n.of($.tester.element(find.byType(ShareView)))!;

  Future<void> waitForShareScreen() =>
      $(ShareView).waitUntilVisible(timeout: const Duration(seconds: 30));

  PatrolFinder chat(String name) => $(RecentChatList)
      .$(Material)
      .containing($(ChatListItemTitle).containing(find.textContaining(name)));

  Future<void> searchChat(String query) async {
    final searchIcon = $(
      SearchableAppBar,
    ).$(TwakeAppBarAction).containing(find.byTooltip(_l10n.search));
    await searchIcon.waitUntilVisible();
    await $.tester.tap(searchIcon.finder);
    await $.pump(const Duration(milliseconds: 300));
    final field = $(SearchableAppBar).$(TextField);
    await field.waitUntilVisible();
    // Patrol's enterText re-checks hit-testability, which the keyboard breaks
    // on iOS.
    await $.tester.enterText(field.finder, query);
    await $.pump(const Duration(milliseconds: 600));
  }

  Future<void> selectChat(String name) async {
    final row = chat(name).first;
    await row.waitUntilVisible();
    await row.tap();
    await $.pump(const Duration(milliseconds: 300));
  }

  Future<void> send() async {
    // The send button only appears once a chat is selected.
    final button = $(TwakeIconButton).containing(find.byTooltip(_l10n.send));
    await button.waitUntilVisible(timeout: const Duration(seconds: 10));
    await $.tester.tap(button.finder);
    await $.pump(const Duration(milliseconds: 500));
  }

  Future<void> waitForOpenedChat(String name) async {
    await $(
      ChatAppBarTitle,
    ).containing(find.textContaining(name)).waitUntilVisible();
    // File shares leave the share screen behind the opening chat for a moment.
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while ($(ShareView).exists && DateTime.now().isBefore(deadline)) {
      await $.pump(const Duration(milliseconds: 200));
    }
    expect($(ShareView).exists, isFalse);
  }
}
