abstract class TimedMuteDatasource {
  Map<String, DateTime> muteEnds();

  Future<void> notifyEveryMessage(String roomId);

  Future<void> dropMuteEnd(String roomId, {DateTime? endingAt});
}
