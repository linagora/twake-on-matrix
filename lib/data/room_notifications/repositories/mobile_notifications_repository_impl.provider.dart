import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_notifications/datasources_impl/mobile_notifications_datasource_impl.provider.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.dart';
import 'package:twake_chat/domain/room_notifications/repositories/mobile_notifications_repository.dart';

part 'mobile_notifications_repository_impl.provider.g.dart';

@riverpod
MobileNotificationsRepository mobileNotificationsRepository(Ref ref) =>
    MobileNotificationsRepositoryImpl(
      ref.watch(mobileNotificationsDatasourceProvider),
    );
