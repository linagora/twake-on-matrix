import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.provider.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/rejoin_archived_room_usecase.dart';

part 'rejoin_archived_room_usecase.provider.g.dart';

@riverpod
RejoinArchivedRoomUseCase rejoinArchivedRoomUseCase(Ref ref) =>
    RejoinArchivedRoomUseCase(ref.watch(archivedRoomJoinerProvider));
