abstract class ConnectionDatasource {
  /// Emits whether the device has a network now, then on every change.
  Stream<bool> watchNetworkAvailable();

  /// Emits whether the last sync reached the homeserver now, then on every
  /// change; true while there is no account.
  Stream<bool> watchServerReachable();
}
