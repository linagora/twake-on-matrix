import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/room_notifications/usecases/set_mobile_notifications_usecase.provider.dart';
import 'package:twake_chat/domain/room_notifications/usecases/watch_mobile_notifications_usecase.provider.dart';

part 'room_mobile_notifications_controller.g.dart';

@riverpod
class RoomMobileNotificationsController
    extends _$RoomMobileNotificationsController {
  @override
  Stream<bool> build(String roomId) =>
      ref.watch(watchMobileNotificationsUseCaseProvider).execute(roomId);

  Future<void> setEnabled({required bool isEnabled}) async {
    final ref = this.ref;
    await ref
        .read(setMobileNotificationsUseCaseProvider)
        .execute(roomId, isEnabled: isEnabled);
    if (!ref.mounted) return;
    state = AsyncData(isEnabled);
  }
}
