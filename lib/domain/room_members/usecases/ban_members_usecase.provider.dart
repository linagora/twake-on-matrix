import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/ban_members_usecase.dart';

part 'ban_members_usecase.provider.g.dart';

@riverpod
BanMembersUseCase banMembersUseCase(Ref ref) =>
    BanMembersUseCase(ref.watch(roomMembersRepositoryProvider));
