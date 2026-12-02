import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/repositories/notification_reminder_repository.dart';

class TurnOnNotificationsUseCase {
  const TurnOnNotificationsUseCase(this._repository);

  final NotificationReminderRepository _repository;

  /// The system no longer shows its dialog once the permission is permanently
  /// denied: only its settings can turn notifications back on.
  Future<NotificationPermission> execute() async {
    final permission = await _repository.permission();
    if (permission == NotificationPermission.permanentlyDenied) {
      await _repository.openSystemSettings();
      return permission;
    }
    if (permission == NotificationPermission.granted) return permission;
    return _repository.requestPermission();
  }
}
