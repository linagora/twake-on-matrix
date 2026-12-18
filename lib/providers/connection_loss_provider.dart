import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/domain/connection/usecases/watch_connection_loss_usecase.provider.dart';

part 'connection_loss_provider.g.dart';

/// What the active account lost: the network or the homeserver; loading
/// until both are known.
@riverpod
Stream<ConnectionLoss> connectionLoss(Ref ref) =>
    ref.watch(watchConnectionLossUseCaseProvider).execute();
