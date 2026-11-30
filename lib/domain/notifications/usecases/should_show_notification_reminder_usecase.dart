import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/repositories/notification_reminder_repository.dart';

class ShouldShowNotificationReminderUseCase {
  const ShouldShowNotificationReminderUseCase(
    this._repository, {
    DateTime Function() clock = DateTime.now,
    this.interval = defaultInterval,
  }) : _clock = clock;

  static const defaultInterval = Duration(days: 7);

  final NotificationReminderRepository _repository;
  final DateTime Function() _clock;

  /// How long « Not now » hides the reminder.
  final Duration interval;

  Future<bool> execute() async {
    if (await _repository.permission() == NotificationPermission.granted) {
      return false;
    }
    final dismissedAt = await _repository.dismissedAt();
    return dismissedAt == null || _clock().difference(dismissedAt) >= interval;
  }
}
