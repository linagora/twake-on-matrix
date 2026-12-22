import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/usecase/room/send_text_message_interactor.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/providers/room_send_queue_service_provider.dart';

part 'chat_providers.g.dart';

@riverpod
SendTextMessageInteractor sendTextMessageInteractor(Ref ref) =>
    SendTextMessageInteractor(
      splitter: const MessageSplitter(maxLength: AppConfig.maxMessageLength),
      sendQueue: ref.watch(roomSendQueueServiceProvider),
    );
