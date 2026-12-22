import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_notifications/repositories/timed_mute_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.dart';

part 'lift_expired_mutes_usecase.provider.g.dart';

@riverpod
LiftExpiredMutesUseCase liftExpiredMutesUseCase(Ref ref, Client client) =>
    LiftExpiredMutesUseCase(ref.watch(timedMuteRepositoryProvider(client)));
