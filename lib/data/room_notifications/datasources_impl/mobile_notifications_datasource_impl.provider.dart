import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_notifications/datasources/mobile_notifications_datasource.dart';
import 'package:twake_chat/data/room_notifications/datasources_impl/mobile_notifications_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'mobile_notifications_datasource_impl.provider.g.dart';

@riverpod
MobileNotificationsDatasource mobileNotificationsDatasource(Ref ref) =>
    MobileNotificationsDatasourceImpl(ref.watch(activeMatrixClientProvider));
