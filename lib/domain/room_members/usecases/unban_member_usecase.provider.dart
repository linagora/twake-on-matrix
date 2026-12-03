import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/unban_member_usecase.dart';

part 'unban_member_usecase.provider.g.dart';

@riverpod
UnbanMemberUseCase unbanMemberUseCase(Ref ref) =>
    UnbanMemberUseCase(ref.watch(roomMembersRepositoryProvider));
