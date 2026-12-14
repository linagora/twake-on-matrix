abstract class TimedMuteRepository {
  Map<String, DateTime> muteEnds();

  Future<DateTime?> muteEndOf(String roomId);

  Future<void> notifyEveryMessage(String roomId);

  Future<void> dropMuteEnd(String roomId, {DateTime? endingAt});
}
