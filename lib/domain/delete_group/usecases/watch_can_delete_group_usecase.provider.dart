import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/delete_group/repositories/delete_group_repository_impl.provider.dart';
import 'package:twake_chat/domain/delete_group/usecases/watch_can_delete_group_usecase.dart';

part 'watch_can_delete_group_usecase.provider.g.dart';

@riverpod
WatchCanDeleteGroupUseCase watchCanDeleteGroupUseCase(Ref ref) =>
    WatchCanDeleteGroupUseCase(ref.watch(deleteGroupRepositoryProvider));
