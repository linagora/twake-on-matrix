import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/presentation/extensions/person_presence_extension.dart';

class PresenceStatusBadge extends StatelessWidget {
  const PresenceStatusBadge({
    super.key,
    required this.presence,
    required this.size,
    required this.child,
    this.style,
  });

  static const moonKey = ValueKey('presence-do-not-disturb-moon');

  final PersonPresence? presence;
  final double size;
  final Widget child;
  final LinagoraPresenceBadgeStyle? style;

  @override
  Widget build(BuildContext context) {
    if (presence?.status != PresenceStatus.doNotDisturb) {
      return LinagoraPresenceBadge(
        presence: presence?.badge,
        size: size,
        style: style,
        child: child,
      );
    }
    final tokens = style ?? LinagoraPresenceBadgeStyle.material();
    final moonSize = tokens.dotSizeFor(size);
    final inset =
        size / 2 * (1 - math.sqrt1_2) - moonSize / 2 - tokens.ringWidth;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: inset,
          bottom: inset,
          child: ExcludeSemantics(
            child: Container(
              key: moonKey,
              width: moonSize + 2 * tokens.ringWidth,
              height: moonSize + 2 * tokens.ringWidth,
              decoration: BoxDecoration(
                color: tokens.ringColor,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.bedtime,
                size: moonSize,
                color: LinagoraSysColors.material().error,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
