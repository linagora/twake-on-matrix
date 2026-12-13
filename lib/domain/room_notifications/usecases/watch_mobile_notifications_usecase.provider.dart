import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_notifications/usecases/watch_mobile_notifications_usecase.dart';

part 'watch_mobile_notifications_usecase.provider.g.dart';

@riverpod
WatchMobileNotificationsUseCase watchMobileNotificationsUseCase(Ref ref) =>
    WatchMobileNotificationsUseCase(
      ref.watch(mobileNotificationsRepositoryProvider),
    );
