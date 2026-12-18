import 'package:twake_chat/domain/room_notifications/repositories/mobile_notifications_repository.dart';

class WatchMobileNotificationsUseCase {
  const WatchMobileNotificationsUseCase(this._repository);

  final MobileNotificationsRepository _repository;

  Stream<bool> execute(String roomId) =>
      _repository.watchMobileNotifications(roomId);
}
