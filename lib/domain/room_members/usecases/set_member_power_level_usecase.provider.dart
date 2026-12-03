import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/set_member_power_level_usecase.dart';

part 'set_member_power_level_usecase.provider.g.dart';

@riverpod
SetMemberPowerLevelUseCase setMemberPowerLevelUseCase(Ref ref) =>
    SetMemberPowerLevelUseCase(ref.watch(roomMembersRepositoryProvider));
