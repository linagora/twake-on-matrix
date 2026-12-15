import 'package:twake_chat/data/room_notifications/datasources/mobile_notifications_datasource.dart';
import 'package:twake_chat/domain/room_notifications/repositories/mobile_notifications_repository.dart';

class MobileNotificationsRepositoryImpl
    implements MobileNotificationsRepository {
  const MobileNotificationsRepositoryImpl(this._datasource);

  final MobileNotificationsDatasource _datasource;

  @override
  Stream<bool> watchMobileNotifications(String roomId) =>
      _datasource.watchMobileNotifications(roomId);

  @override
  Future<void> setMobileNotifications(
    String roomId, {
    required bool isEnabled,
  }) => _datasource.setMobileNotifications(roomId, isEnabled: isEnabled);
}
