abstract class ForcedUpdateSwitchDatasource {
  /// False when the server of the account on screen stops the forced update.
  Future<bool> isOn();
}
