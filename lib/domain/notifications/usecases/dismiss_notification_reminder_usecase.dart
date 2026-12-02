import 'package:twake_chat/domain/notifications/repositories/notification_reminder_repository.dart';

class DismissNotificationReminderUseCase {
  const DismissNotificationReminderUseCase(
    this._repository, {
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock;

  final NotificationReminderRepository _repository;
  final DateTime Function() _clock;

  Future<void> execute() => _repository.saveDismissedAt(_clock());
}
