import 'package:twake_chat/domain/room_notifications/repositories/mobile_notifications_repository.dart';

class SetMobileNotificationsUseCase {
  const SetMobileNotificationsUseCase(this._repository);

  final MobileNotificationsRepository _repository;

  Future<void> execute(String roomId, {required bool isEnabled}) =>
      _repository.setMobileNotifications(roomId, isEnabled: isEnabled);
}
