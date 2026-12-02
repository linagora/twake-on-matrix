import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/usecases/should_show_notification_reminder_usecase.dart';

import '../fake_notification_reminder_repository.dart';

void main() {
  final now = DateTime(2026, 11, 27, 10);

  Future<bool> shouldShow({
    required NotificationPermission permission,
    DateTime? dismissedAt,
    Duration interval = ShouldShowNotificationReminderUseCase.defaultInterval,
  }) => ShouldShowNotificationReminderUseCase(
    FakeNotificationReminderRepository(
      currentPermission: permission,
      storedDismissedAt: dismissedAt,
    ),
    clock: () => now,
    interval: interval,
  ).execute();

  test('execute_whenGranted_hidesTheReminder', () async {
    expect(
      await shouldShow(permission: NotificationPermission.granted),
      isFalse,
    );
  });

  test('execute_whenDeniedAndNeverDismissed_showsTheReminder', () async {
    expect(await shouldShow(permission: NotificationPermission.denied), isTrue);
    expect(
      await shouldShow(permission: NotificationPermission.permanentlyDenied),
      isTrue,
    );
  });

  test('execute_whenDismissedLessThanAWeekAgo_hidesTheReminder', () async {
    expect(
      await shouldShow(
        permission: NotificationPermission.denied,
        dismissedAt: now.subtract(const Duration(days: 6, hours: 23)),
      ),
      isFalse,
    );
  });

  test('execute_whenDismissedAWeekAgo_showsTheReminderAgain', () async {
    expect(
      await shouldShow(
        permission: NotificationPermission.denied,
        dismissedAt: now.subtract(
          ShouldShowNotificationReminderUseCase.defaultInterval,
        ),
      ),
      isTrue,
    );
  });

  test(
    'execute_withAnotherInterval_showsTheReminderFromThatInterval',
    () async {
      const interval = Duration(days: 2);

      expect(
        await shouldShow(
          permission: NotificationPermission.denied,
          dismissedAt: now.subtract(interval - const Duration(seconds: 1)),
          interval: interval,
        ),
        isFalse,
      );
      expect(
        await shouldShow(
          permission: NotificationPermission.denied,
          dismissedAt: now.subtract(interval),
          interval: interval,
        ),
        isTrue,
      );
    },
  );
}
