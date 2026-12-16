import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source.provider.dart';
import 'package:twake_chat/domain/poll/usecases/end_poll_usecase.dart';
import 'package:twake_chat/pages/chat/providers/chat_providers.dart';

part 'end_poll_usecase.provider.g.dart';

@riverpod
EndPollUseCase endPollUseCase(Ref ref) => EndPollUseCase(
  source: ref.watch(pollSourceProvider),
  sendQueue: ref.watch(roomSendQueueServiceProvider),
);
