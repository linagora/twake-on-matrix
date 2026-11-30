import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/usecases/turn_on_notifications_usecase.dart';

import '../fake_notification_reminder_repository.dart';

void main() {
  test('execute_whenDenied_asksThePermission', () async {
    final repository = FakeNotificationReminderRepository();

    final permission = await TurnOnNotificationsUseCase(repository).execute();

    expect(permission, NotificationPermission.granted);
    expect(repository.requestCalls, 1);
    expect(repository.openSettingsCalls, 0);
  });

  test('execute_whenPermanentlyDenied_opensTheSystemSettings', () async {
    final repository = FakeNotificationReminderRepository(
      currentPermission: NotificationPermission.permanentlyDenied,
    );

    final permission = await TurnOnNotificationsUseCase(repository).execute();

    expect(permission, NotificationPermission.permanentlyDenied);
    expect(repository.requestCalls, 0);
    expect(repository.openSettingsCalls, 1);
  });

  test('execute_whenGranted_doesNothing', () async {
    final repository = FakeNotificationReminderRepository(
      currentPermission: NotificationPermission.granted,
    );

    await TurnOnNotificationsUseCase(repository).execute();

    expect(repository.requestCalls, 0);
    expect(repository.openSettingsCalls, 0);
  });
}
