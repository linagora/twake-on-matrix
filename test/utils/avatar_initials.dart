import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/avatar/secondary_avatar.dart';

const largeTextScreens = [
  (402.0, 1.94),
  (402.0, 3.12),
  (360.0, 1.94),
  (360.0, 3.12),
];

extension AvatarInitials on WidgetTester {
  void expectInitialsInsideAvatar(String initials) {
    final circle = getRect(
      find.descendant(
        of: find.byType(SecondaryAvatar),
        matching: find.byType(ClipRRect),
      ),
    );
    final text = getRect(find.text(initials));
    for (final corner in [
      text.topLeft,
      text.topRight,
      text.bottomLeft,
      text.bottomRight,
    ]) {
      expect(
        (corner - circle.center).distance,
        lessThanOrEqualTo(circle.width / 2),
        reason: '$initials $text does not fit the circle $circle',
      );
    }
  }
}
