import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/delete_group/repositories/delete_group_repository_impl.provider.dart';
import 'package:twake_chat/domain/delete_group/usecases/delete_group_usecase.dart';

part 'delete_group_usecase.provider.g.dart';

@riverpod
DeleteGroupUseCase deleteGroupUseCase(Ref ref) =>
    DeleteGroupUseCase(ref.watch(deleteGroupRepositoryProvider));
