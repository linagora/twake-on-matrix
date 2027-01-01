import 'package:timezone/data/latest_all.dart';
import 'package:timezone/timezone.dart';
import 'package:twake_chat/domain/meeting/sources/time_zone_offsets_source.dart';

class TimeZoneOffsetsSourceImpl implements TimeZoneOffsetsSource {
  /// The whole database: browsers still send old names such as
  /// `Asia/Calcutta`, which the smaller ones leave out.
  late final LocationDatabase _database = _load();

  @override
  Duration offsetAt(String timeZone, DateTime instant) {
    final location = _database.locations[timeZone];
    return Duration(
      milliseconds:
          location?.timeZone(instant.millisecondsSinceEpoch).offset ?? 0,
    );
  }

  LocationDatabase _load() {
    initializeTimeZones();
    return timeZoneDatabase;
  }
}
