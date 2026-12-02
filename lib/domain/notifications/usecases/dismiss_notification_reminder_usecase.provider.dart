import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/notifications/repositories/notification_reminder_repository_impl.provider.dart';
import 'package:twake_chat/domain/notifications/usecases/dismiss_notification_reminder_usecase.dart';

part 'dismiss_notification_reminder_usecase.provider.g.dart';

@riverpod
DismissNotificationReminderUseCase dismissNotificationReminderUseCase(
  Ref ref,
) => DismissNotificationReminderUseCase(
  ref.watch(notificationReminderRepositoryProvider),
);
