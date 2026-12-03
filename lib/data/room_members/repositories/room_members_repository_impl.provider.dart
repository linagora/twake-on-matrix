import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_members/datasources_impl/room_members_datasource_impl.provider.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.dart';
import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

part 'room_members_repository_impl.provider.g.dart';

@riverpod
RoomMembersRepository roomMembersRepository(Ref ref) =>
    RoomMembersRepositoryImpl(ref.watch(roomMembersDatasourceProvider));
