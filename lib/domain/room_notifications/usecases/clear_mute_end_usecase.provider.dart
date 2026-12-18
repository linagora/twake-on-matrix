import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_notifications/repositories/timed_mute_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_notifications/usecases/clear_mute_end_usecase.dart';

part 'clear_mute_end_usecase.provider.g.dart';

@riverpod
ClearMuteEndUseCase clearMuteEndUseCase(Ref ref, Client client) =>
    ClearMuteEndUseCase(ref.watch(timedMuteRepositoryProvider(client)));
