import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/notifications/datasources/notification_reminder_datasource.dart';
import 'package:twake_chat/data/notifications/datasources_impl/notification_reminder_datasource_impl.dart';

part 'notification_reminder_datasource_impl.provider.g.dart';

@riverpod
NotificationReminderDatasource notificationReminderDatasource(Ref ref) =>
    const NotificationReminderDatasourceImpl();
