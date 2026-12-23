import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

extension StatusPresetView on StatusPreset {
  String label(L10n l10n) => switch (this) {
    StatusPreset.available => l10n.statusAvailable,
    StatusPreset.away => l10n.statusAway,
    StatusPreset.doNotDisturb => l10n.doNotDisturb,
    StatusPreset.onHoliday => l10n.statusOnHoliday,
    StatusPreset.offline => l10n.offline,
  };

  Widget indicator(BuildContext context) {
    final badge = LinagoraPresenceBadgeStyle.material();
    return switch (this) {
      StatusPreset.available => _dot(badge.onlineColor),
      StatusPreset.away => _dot(badge.awayColor),
      StatusPreset.doNotDisturb => Icon(
        Icons.bedtime,
        size: 20,
        color: badge.doNotDisturbColor,
      ),
      StatusPreset.onHoliday => const ExcludeSemantics(
        child: Text('🏖️', style: TextStyle(fontSize: 16)),
      ),
      StatusPreset.offline => _dot(Theme.of(context).colorScheme.outline),
    };
  }

  Widget _dot(Color color) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
