import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/notifications/datasources/notification_permission_datasource.dart';
import 'package:twake_chat/data/notifications/datasources_impl/notification_permission_datasource_impl.dart';

part 'notification_permission_datasource_impl.provider.g.dart';

@riverpod
NotificationPermissionDatasource notificationPermissionDatasource(Ref ref) =>
    const NotificationPermissionDatasourceImpl();
