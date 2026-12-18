import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/remove_member_usecase.dart';

part 'remove_member_usecase.provider.g.dart';

@riverpod
RemoveMemberUseCase removeMemberUseCase(Ref ref) =>
    RemoveMemberUseCase(ref.watch(roomMembersRepositoryProvider));
