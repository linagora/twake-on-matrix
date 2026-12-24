import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

part 'drive_save_batch.provider.g.dart';

@Riverpod(keepAlive: true)
class DriveSaveBatchNotifier extends _$DriveSaveBatchNotifier {
  @override
  DriveSaveBatch? build() {
    ref.watch(activeUserIdProvider);
    return null;
  }

  void start() => state = null;

  void publish(DriveSaveBatch batch) => state = batch;
}
