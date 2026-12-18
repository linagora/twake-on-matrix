import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

import 'activity_test_support.dart';

final _markAllRead = find.byTooltip('Mark all read');

ActivityItem get _unreadRoom => UnreadRoomItem(
  roomId: '!room:example.org',
  roomName: 'Room',
  time: (12, 0).today,
  lastMessage: 'hello',
).item;

/// The header of Activity is the header of every page (D42): the title, its
/// count after it, and « Mark all read » in a capsule on a phone.
void main() {
  _phoneTests();
  _titleAndWideTests();
}

void _phoneTests() {
  testWidgets('on a phone, « Mark all read » is a double check in a capsule', (
    tester,
  ) async {
    await pumpActivityPage(
      tester,
      ActivityPageSetup(
        repository: FakeActivityRepository(items: [_unreadRoom]),
      ),
    );

    expect(find.byType(TwakeAppBar), findsOneWidget);
    expect(
      find.descendant(of: _markAllRead, matching: find.byIcon(Icons.done_all)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: _markAllRead, matching: find.byType(FloatingCapsule)),
      findsOneWidget,
    );
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('on a phone, with nothing unread, « Mark all read » is '
      'disabled', (tester) async {
    await pumpActivityPage(
      tester,
      ActivityPageSetup(repository: FakeActivityRepository()),
    );

    final button = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.done_all),
        matching: find.byType(IconButton),
      ),
    );
    expect(button.onPressed, isNull);
  });
}

void _titleAndWideTests() {
  testWidgets('the count of mentions follows the title', (tester) async {
    await pumpActivityPage(
      tester,
      ActivityPageSetup(repository: FakeActivityRepository(mentionCount: 4)),
    );

    final title = tester.getRect(find.text('Activity'));
    final count = tester.getRect(find.text('4'));
    expect(count.left, greaterThan(title.right));
    expect(count.center.dy, closeTo(title.center.dy, 1));
  });

  testWidgets('on a wide screen, « Mark all read » stays a text button', (
    tester,
  ) async {
    await pumpActivityPage(
      tester,
      ActivityPageSetup(
        repository: FakeActivityRepository(items: [_unreadRoom]),
        wide: true,
      ),
    );

    expect(
      find.ancestor(
        of: find.text('Mark all read'),
        matching: find.byType(TextButton),
      ),
      findsOneWidget,
    );
    expect(find.byType(FloatingCapsule), findsNothing);
  });
}
