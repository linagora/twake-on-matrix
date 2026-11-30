import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/repositories/notification_reminder_repository.dart';

class ShouldShowNotificationReminderUseCase {
  const ShouldShowNotificationReminderUseCase(
    this._repository, {
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock;

  static const reminderInterval = Duration(days: 7);

  final NotificationReminderRepository _repository;
  final DateTime Function() _clock;

  Future<bool> execute() async {
    if (await _repository.permission() == NotificationPermission.granted) {
      return false;
    }
    final dismissedAt = await _repository.dismissedAt();
    return dismissedAt == null ||
        _clock().difference(dismissedAt) >= reminderInterval;
  }
}
