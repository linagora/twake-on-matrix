import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_subtitle.dart';

import '../../utils/every_message_badge/stored_account.dart';

class _Row {
  const _Row(this.tester);

  final WidgetTester tester;

  /// Three unread messages, one of them a mention.
  Future<StoredAccount> _threeUnread(
    RoomLevel level, {
    required bool isOn,
  }) async {
    final account = await StoredAccount.open();
    await account.receiveLevel(level);
    await account.receiveBadgeEveryMessage(isOn);
    await account.receiveInTeam(
      [message(r'$1'), message(r'$2'), message(r'$3')],
      notified: 1,
      highlighted: 1,
    );
    return account;
  }

  Future<void> pump(RoomLevel level, {required bool isOn}) async {
    final account = (await tester.runAsync(
      () => _threeUnread(level, isOn: isOn),
    ))!;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: ChatListItemSubtitle(
              room: account.team,
              previewResult: RoomPreviewFound(account.team.lastEvent!),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Color? colorAround(String count) {
    final badge = tester.widget<AnimatedContainer>(
      find.ancestor(
        of: find.text(count),
        matching: find.byType(AnimatedContainer),
      ),
    );
    return (badge.decoration as BoxDecoration?)?.color;
  }

  ColorScheme get colors =>
      Theme.of(tester.element(find.byType(ChatListItemSubtitle))).colorScheme;
}

/// A row of the chat list for a room with "Badge every new message".
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('at Mentions only, the row is the one of All messages', (
    tester,
  ) async {
    final row = _Row(tester);
    await row.pump(RoomLevel.mentionsOnly, isOn: true);

    expect(row.colorAround('3'), row.colors.error);
    expect(find.text('@'), findsOneWidget);
  });

  testWidgets('at Mentions only without the option, the count stays grey', (
    tester,
  ) async {
    final row = _Row(tester);
    await row.pump(RoomLevel.mentionsOnly, isOn: false);

    expect(row.colorAround('1'), isNot(row.colors.error));
  });

  testWidgets('at Nothing, the count shows without a mention mark', (
    tester,
  ) async {
    final row = _Row(tester);
    await row.pump(RoomLevel.nothing, isOn: true);

    expect(row.colorAround('3'), row.colors.primary);
    expect(find.text('@'), findsNothing);
  });
}
