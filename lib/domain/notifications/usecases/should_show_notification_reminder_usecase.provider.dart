import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/notifications/repositories/notification_reminder_repository_impl.provider.dart';
import 'package:twake_chat/domain/notifications/usecases/should_show_notification_reminder_usecase.dart';

part 'should_show_notification_reminder_usecase.provider.g.dart';

@riverpod
ShouldShowNotificationReminderUseCase shouldShowNotificationReminderUseCase(
  Ref ref,
) => ShouldShowNotificationReminderUseCase(
  ref.watch(notificationReminderRepositoryProvider),
);
