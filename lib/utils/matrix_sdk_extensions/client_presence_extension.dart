import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources_impl/own_do_not_disturb_rule.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';

extension ClientPresenceExtension on Client {
  Future<PresenceType> readOwnPresenceType(StatusPresetStore presets) async {
    final userId = userID;
    final preset = userId == null
        ? StatusPreset.available
        : await presets.read(StatusPresetOwner(userId));
    return preset.presenceTypeWhen(isMuted: OwnDoNotDisturbRule.of(this).isOn);
  }

  Future<PresenceType?> syncPresenceFor(
    PresenceType? requested,
    StatusPresetStore presets,
  ) async {
    if (requested == PresenceType.offline) return requested;
    final own = await readOwnPresenceType(presets);
    return own == PresenceType.online ? requested : own;
  }
}

extension StatusPresetPresence on StatusPreset {
  PresenceType presenceTypeWhen({required bool isMuted}) {
    if (isMuted) return PresenceType.unavailable;
    if (this == StatusPreset.doNotDisturb) return PresenceType.online;
    return presence.presenceType;
  }
}

extension PresenceStatusType on PresenceStatus {
  PresenceType get presenceType => switch (this) {
    PresenceStatus.online => PresenceType.online,
    PresenceStatus.offline => PresenceType.offline,
    PresenceStatus.away ||
    PresenceStatus.doNotDisturb => PresenceType.unavailable,
  };
}
