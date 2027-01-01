import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/direct_chat/repositories/ignored_users_repository_impl.provider.dart';
import 'package:twake_chat/domain/direct_chat/usecases/unblock_user_usecase.dart';

part 'unblock_user_usecase.provider.g.dart';

@riverpod
UnblockUserUseCase unblockUserUseCase(Ref ref) =>
    UnblockUserUseCase(ref.watch(ignoredUsersRepositoryProvider));
