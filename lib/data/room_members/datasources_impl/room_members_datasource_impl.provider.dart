import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_members/datasources/room_members_datasource.dart';
import 'package:twake_chat/data/room_members/datasources_impl/room_members_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'room_members_datasource_impl.provider.g.dart';

@riverpod
RoomMembersDatasource roomMembersDatasource(Ref ref) =>
    RoomMembersDatasourceImpl(ref.watch(activeMatrixClientProvider));
