import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/check_scheduled_messages_support_usecase.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/get_scheduled_messages_usecase.provider.dart';

part 'room_scheduled_messages_provider.g.dart';

@riverpod
Future<List<ScheduledMessage>> roomScheduledMessages(
  Ref ref,
  String roomId,
) async {
  final checkSupport = ref.watch(checkScheduledMessagesSupportUseCaseProvider);
  final getMessages = ref.watch(getScheduledMessagesUseCaseProvider);
  if (!await checkSupport.execute()) return const [];
  return getMessages.execute(roomId);
}
