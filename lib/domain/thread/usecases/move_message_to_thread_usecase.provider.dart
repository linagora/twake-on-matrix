import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/data/thread/repositories/thread_move_repository.provider.dart';
import 'package:twake_chat/domain/thread/policy/move_to_thread_policy.dart';
import 'package:twake_chat/domain/thread/usecases/move_message_to_thread_usecase.dart';

part 'move_message_to_thread_usecase.provider.g.dart';

@riverpod
MoveMessageToThreadUseCase moveMessageToThreadUseCase(Ref ref) =>
    MoveMessageToThreadUseCase(
      ref.watch(threadMoveRepositoryProvider),
      MoveToThreadPolicy(threadsEnabled: AppConfig.threadsEnabled),
    );
