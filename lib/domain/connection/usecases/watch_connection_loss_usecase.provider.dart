import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/connection/repositories/connection_repository_impl.provider.dart';
import 'package:twake_chat/domain/connection/usecases/watch_connection_loss_usecase.dart';

part 'watch_connection_loss_usecase.provider.g.dart';

@riverpod
WatchConnectionLossUseCase watchConnectionLossUseCase(Ref ref) =>
    WatchConnectionLossUseCase(ref.watch(connectionRepositoryProvider));
