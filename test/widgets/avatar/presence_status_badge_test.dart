import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/widgets/avatar/presence_status_badge.dart';

Future<void> _pump(
  WidgetTester tester,
  PersonPresence? presence, {
  LinagoraPresenceBadgeStyle? style,
}) => tester.pumpWidget(
  Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: PresenceStatusBadge(
        presence: presence,
        size: 48,
        style: style,
        child: const SizedBox.square(dimension: 48),
      ),
    ),
  ),
);

void main() {
  testWidgets('draws the moon in the ring colour of the given style', (
    tester,
  ) async {
    const ring = Color(0xFF123456);
    await _pump(
      tester,
      const PersonPresence(status: PresenceStatus.doNotDisturb),
      style: LinagoraPresenceBadgeStyle.material().copyWith(ringColor: ring),
    );

    final moon = tester.widget<Container>(
      find.byKey(PresenceStatusBadge.moonKey),
    );
    expect((moon.decoration as BoxDecoration).color, ring);
    expect(find.byKey(const ValueKey('linagora-presence-dot')), findsNothing);
  });

  testWidgets('draws the moon in the error colour, not the away colour', (
    tester,
  ) async {
    await _pump(
      tester,
      const PersonPresence(status: PresenceStatus.doNotDisturb),
    );

    final moon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(PresenceStatusBadge.moonKey),
        matching: find.byType(Icon),
      ),
    );
    expect(moon.color, LinagoraSysColors.material().error);
    expect(moon.color, isNot(LinagoraPresenceBadgeStyle.material().awayColor));
  });

  for (final presence in [
    null,
    const PersonPresence(status: PresenceStatus.online),
    const PersonPresence(status: PresenceStatus.away),
    const PersonPresence(status: PresenceStatus.offline),
  ]) {
    testWidgets('draws no moon for ${presence?.status}', (tester) async {
      await _pump(tester, presence);

      expect(find.byKey(PresenceStatusBadge.moonKey), findsNothing);
    });
  }
}
