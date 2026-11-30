import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/notifications/usecases/dismiss_notification_reminder_usecase.dart';

import '../fake_notification_reminder_repository.dart';

void main() {
  test('execute_always_keepsWhenTheReminderWasDismissed', () async {
    final now = DateTime(2026, 11, 27, 10);
    final repository = FakeNotificationReminderRepository();

    await DismissNotificationReminderUseCase(
      repository,
      clock: () => now,
    ).execute();

    expect(repository.storedDismissedAt, now);
  });
}
