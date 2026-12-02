import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/notifications/repositories/notification_reminder_repository_impl.provider.dart';
import 'package:twake_chat/domain/notifications/usecases/turn_on_notifications_usecase.dart';

part 'turn_on_notifications_usecase.provider.g.dart';

@riverpod
TurnOnNotificationsUseCase turnOnNotificationsUseCase(Ref ref) =>
    TurnOnNotificationsUseCase(
      ref.watch(notificationReminderRepositoryProvider),
    );
