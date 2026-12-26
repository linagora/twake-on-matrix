import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/unread_mention_jump_button.dart';
import 'package:twake_chat/pages/chat/unread_mention_jump_controller.dart';

import '../../utils/accessible_name.dart';

void main() {
  const roomId = '!room:example.com';
  late ProviderContainer container;
  late List<String> jumps;
  late bool jumpLands;
  Completer<bool>? landing;

  setUp(() {
    container = ProviderContainer.test(retry: (_, _) => null);
    jumps = [];
    jumpLands = true;
    landing = null;
  });

  Future<bool> recordJump(String eventId) async {
    jumps.add(eventId);
    return landing?.future ?? jumpLands;
  }

  Future<void> pumpButton(
    WidgetTester tester,
    List<String> unreadMentionEventIds,
  ) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Center(
            child: UnreadMentionJumpButton(
              roomId: roomId,
              unreadMentionEventIds: unreadMentionEventIds,
              onJump: recordJump,
            ),
          ),
        ),
      ),
    ),
  );

  Finder mentionButton() => find.byIcon(Icons.alternate_email);

  testWidgets('is hidden without unread mentions', (tester) async {
    await pumpButton(tester, const []);

    expect(mentionButton(), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('shows the unread mention count on the button', (tester) async {
    await pumpButton(tester, const [r'$a', r'$b']);

    expect(mentionButton(), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.byTooltip('Jump to unread mention'), findsOneWidget);
  });

  for (final (ids, count) in [
    (const [r'$a'], '1 unread mention'),
    (const [r'$a', r'$b', r'$c'], '3 unread mentions'),
  ]) {
    testWidgets('a screen reader hears "$count" on one activatable button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpButton(tester, ids);

      final jump = byAccessibleName(RegExp('Jump to unread mention'));
      expect(jump, findsOneWidget);
      final node = jump.evaluate().single;
      final name = accessibleName(node);
      expect(name, matches(RegExp('$count\\b')));
      expect(name, isNot(contains('message')));
      expect(name.replaceFirst(count, ''), isNot(matches(RegExp(r'\d'))));
      expect(isActivatableButton(node), isTrue);
      expect(byAccessibleName(RegExp('^${ids.length}\$')), findsNothing);
      handle.dispose();
    });
  }

  testWidgets('hides once no unread mention remains', (tester) async {
    await pumpButton(tester, const [r'$a']);
    expect(mentionButton(), findsOneWidget);

    await pumpButton(tester, const []);

    expect(mentionButton(), findsNothing);
  });

  testWidgets('each tap jumps to the next unread mention, oldest first', (
    tester,
  ) async {
    await pumpButton(tester, const [r'$a', r'$b']);

    await tester.tap(mentionButton());
    await tester.tap(mentionButton());
    await tester.tap(mentionButton());

    expect(jumps, [r'$a', r'$b', r'$a']);
  });

  testWidgets('a jump that does not land leaves that mention as the next', (
    tester,
  ) async {
    await pumpButton(tester, const [r'$a', r'$b']);

    jumpLands = false;
    await tester.tap(mentionButton());
    jumpLands = true;
    await tester.tap(mentionButton());
    await tester.tap(mentionButton());

    expect(jumps, [r'$a', r'$a', r'$b']);
  });

  testWidgets('a jump that lands after the mentions are gone marks nothing', (
    tester,
  ) async {
    landing = Completer<bool>();
    await pumpButton(tester, const [r'$a']);
    await tester.tap(mentionButton());

    await pumpButton(tester, const []);
    expect(
      container.exists(unreadMentionJumpControllerProvider(roomId)),
      isFalse,
    );
    landing!.complete(true);
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
