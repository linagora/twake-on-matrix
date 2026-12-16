abstract class TimedMuteDatasource {
  Map<String, DateTime> muteEnds();

  Future<DateTime?> muteEndOf(String roomId);

  Future<void> notifyEveryMessage(String roomId);

  /// Whether an end was removed.
  Future<bool> dropMuteEnd(String roomId, {DateTime? endingAt});

  /// Runs [action] after the ones started before it on this account.
  Future<T> exclusively<T>(Future<T> Function() action);
}
