abstract interface class TimeZoneOffsetsSource {
  /// The offset of the IANA zone [timeZone] at [instant], or zero when the zone
  /// is unknown.
  Duration offsetAt(String timeZone, DateTime instant);
}
