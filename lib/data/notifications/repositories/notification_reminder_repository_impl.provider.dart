import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/notifications/datasources_impl/notification_permission_datasource_impl.provider.dart';
import 'package:twake_chat/data/notifications/datasources_impl/notification_reminder_datasource_impl.provider.dart';
import 'package:twake_chat/data/notifications/repositories/notification_reminder_repository_impl.dart';
import 'package:twake_chat/domain/notifications/repositories/notification_reminder_repository.dart';

part 'notification_reminder_repository_impl.provider.g.dart';

@riverpod
NotificationReminderRepository notificationReminderRepository(Ref ref) =>
    NotificationReminderRepositoryImpl(
      ref.watch(notificationPermissionDatasourceProvider),
      ref.watch(notificationReminderDatasourceProvider),
    );
