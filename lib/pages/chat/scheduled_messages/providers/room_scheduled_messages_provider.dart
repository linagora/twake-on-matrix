import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/check_scheduled_messages_support_usecase.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/get_scheduled_messages_usecase.provider.dart';

part 'room_scheduled_messages_provider.g.dart';

@riverpod
class RoomScheduledMessages extends _$RoomScheduledMessages {
  Object? _readInFlight;
  bool _readsAgainAfterThisRead = false;

  @override
  Future<List<ScheduledMessage>> build(String roomId) async {
    final checkSupport = ref.watch(
      checkScheduledMessagesSupportUseCaseProvider,
    );
    final getMessages = ref.watch(getScheduledMessagesUseCaseProvider);
    final read = Object();
    _readInFlight = read;
    _readsAgainAfterThisRead = false;
    try {
      if (!await checkSupport.execute()) return const [];
      return await getMessages.execute(roomId);
    } finally {
      if (identical(_readInFlight, read)) _finishRead();
    }
  }

  void _finishRead() {
    _readInFlight = null;
    if (_readsAgainAfterThisRead && ref.mounted) {
      _readsAgainAfterThisRead = false;
      ref.invalidateSelf();
    }
  }

  void readAgain() {
    if (_readInFlight != null) {
      _readsAgainAfterThisRead = true;
      return;
    }
    ref.invalidateSelf();
  }
}
