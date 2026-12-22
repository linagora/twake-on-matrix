import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/widgets/avatar/secondary_avatar.dart';

const _moonKey = ValueKey('linagora-presence-moon');
const _dotKey = ValueKey('linagora-presence-dot');

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required PersonPresence presence,
    double expanded = 0,
  }) async {
    final controller = AnimationController(vsync: tester, value: expanded);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SecondaryAvatar(
          animationController: controller,
          name: 'Alice',
          presence: presence,
        ),
      ),
    );
  }

  testWidgets('shows the moon of a person in Do not disturb', (tester) async {
    await pump(
      tester,
      presence: const PersonPresence(status: PresenceStatus.doNotDisturb),
    );

    expect(find.byKey(_moonKey), findsOneWidget);
    expect(find.byKey(_dotKey), findsNothing);
  });

  testWidgets('shows the dot of a person who is away', (tester) async {
    await pump(
      tester,
      presence: const PersonPresence(status: PresenceStatus.away),
    );

    expect(find.byKey(_dotKey), findsOneWidget);
    expect(find.byKey(_moonKey), findsNothing);
  });

  testWidgets('hides the moon on the expanded picture', (tester) async {
    await pump(
      tester,
      presence: const PersonPresence(status: PresenceStatus.doNotDisturb),
      expanded: 1,
    );

    expect(find.byKey(_moonKey), findsNothing);
  });
}
