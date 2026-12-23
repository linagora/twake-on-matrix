import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.provider.dart';
import 'package:twake_chat/data/meeting/repositories/room_meetings_repository_impl.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';

part 'room_meetings_repository_impl.provider.g.dart';

@riverpod
RoomMeetingsRepository roomMeetingsRepository(Ref ref) =>
    RoomMeetingsRepositoryImpl(ref.watch(roomMeetingsDatasourceProvider));
