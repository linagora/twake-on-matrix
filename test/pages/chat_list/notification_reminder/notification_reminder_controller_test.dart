import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/notifications/repositories/notification_reminder_repository_impl.provider.dart';
import 'package:twake_chat/pages/chat_list/notification_reminder/notification_reminder_controller.dart';

import '../../../domain/notifications/fake_notification_reminder_repository.dart';

Future<ProviderContainer> _loadFailing() async {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      notificationReminderRepositoryProvider.overrideWithValue(
        FailingNotificationReminderRepository(),
      ),
    ],
  );
  container.listen(notificationReminderControllerProvider, (_, _) {});
  await pumpEventQueue();
  return container;
}

void main() {
  group('NotificationReminderController, when the repository fails', () {
    test('build_hidesTheReminderAsAnError', () async {
      final container = await _loadFailing();

      final state = container.read(notificationReminderControllerProvider);
      expect(state.hasError, isTrue);
      expect(state.value, isNull);
    });

    test('refresh_keepsTheError', () async {
      final container = await _loadFailing();

      await container
          .read(notificationReminderControllerProvider.notifier)
          .refresh();

      expect(
        container.read(notificationReminderControllerProvider).hasError,
        isTrue,
      );
    });

    test('dismiss_stillHidesTheReminder', () async {
      final container = await _loadFailing();

      await container
          .read(notificationReminderControllerProvider.notifier)
          .dismiss();

      expect(
        container.read(notificationReminderControllerProvider).value,
        false,
      );
    });

    test('turnOn_leavesTheStateAsItWas', () async {
      final container = await _loadFailing();
      final before = container.read(notificationReminderControllerProvider);

      await container
          .read(notificationReminderControllerProvider.notifier)
          .turnOn();

      expect(container.read(notificationReminderControllerProvider), before);
    });
  });
}
