import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source.provider.dart';
import 'package:twake_chat/domain/poll/policy/poll_choice.dart';
import 'package:twake_chat/domain/poll/usecases/vote_poll_usecase.dart';
import 'package:twake_chat/providers/room_send_queue_service_provider.dart';

part 'vote_poll_usecase.provider.g.dart';

@riverpod
VotePollUseCase votePollUseCase(Ref ref) => VotePollUseCase(
  source: ref.watch(pollSourceProvider),
  choice: const PollChoice(),
  sendQueue: ref.watch(roomSendQueueServiceProvider),
);
