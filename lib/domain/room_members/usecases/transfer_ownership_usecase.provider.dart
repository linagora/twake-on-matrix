import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/transfer_ownership_usecase.dart';

part 'transfer_ownership_usecase.provider.g.dart';

@riverpod
TransferOwnershipUseCase transferOwnershipUseCase(Ref ref) =>
    TransferOwnershipUseCase(ref.watch(roomMembersRepositoryProvider));
