import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.provider.dart';
import 'package:twake_chat/data/meeting/repositories/room_meetings_repository_impl.provider.dart';
import 'package:twake_chat/domain/meeting/usecases/watch_room_meetings_usecase.dart';

part 'watch_room_meetings_usecase.provider.g.dart';

@riverpod
WatchRoomMeetingsUseCase watchRoomMeetingsUseCase(Ref ref) =>
    WatchRoomMeetingsUseCase(
      ref.watch(roomMeetingsRepositoryProvider),
      clock: ref.watch(roomMeetingsClockProvider),
    );
