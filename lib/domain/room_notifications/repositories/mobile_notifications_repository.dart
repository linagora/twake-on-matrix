abstract class MobileNotificationsRepository {
  Stream<bool> watchMobileNotifications(String roomId);

  Future<void> setMobileNotifications(String roomId, {required bool isEnabled});
}
