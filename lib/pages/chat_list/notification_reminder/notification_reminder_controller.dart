import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/usecases/dismiss_notification_reminder_usecase.provider.dart';
import 'package:twake_chat/domain/notifications/usecases/should_show_notification_reminder_usecase.provider.dart';
import 'package:twake_chat/domain/notifications/usecases/turn_on_notifications_usecase.provider.dart';

part 'notification_reminder_controller.g.dart';

/// Whether the chat list reminds the user to turn notifications on.
@riverpod
class NotificationReminderController extends _$NotificationReminderController {
  @override
  Future<bool> build() =>
      ref.watch(shouldShowNotificationReminderUseCaseProvider).execute();

  Future<void> refresh() async {
    final visible = await AsyncValue.guard(
      ref.read(shouldShowNotificationReminderUseCaseProvider).execute,
    );
    if (!ref.mounted) return;
    state = visible;
  }

  Future<void> dismiss() async {
    state = const AsyncData(false);
    // Unsaved, the reminder only comes back at the next start.
    await AsyncValue.guard(
      ref.read(dismissNotificationReminderUseCaseProvider).execute,
    );
  }

  Future<void> turnOn() async {
    final permission = await AsyncValue.guard(
      ref.read(turnOnNotificationsUseCaseProvider).execute,
    );
    if (!ref.mounted) return;
    if (permission.value == NotificationPermission.granted) {
      state = const AsyncData(false);
    }
  }
}
