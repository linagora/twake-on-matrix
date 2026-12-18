import 'package:twake_chat/domain/presence/entities/person_presence.dart';

enum StatusPreset {
  available(PresenceStatus.online),
  away(PresenceStatus.away),
  doNotDisturb(PresenceStatus.away),
  onHoliday(PresenceStatus.away),
  offline(PresenceStatus.offline);

  const StatusPreset(this.presence);

  final PresenceStatus presence;
}
