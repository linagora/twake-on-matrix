import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'room_meetings_datasource_impl.provider.g.dart';

@riverpod
RoomMeetingsRepository roomMeetingsRepository(Ref ref) =>
    RoomMeetingsDatasourceImpl(ref.watch(activeMatrixClientProvider));
