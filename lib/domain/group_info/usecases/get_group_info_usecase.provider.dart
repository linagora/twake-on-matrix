import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/group_info/repositories/group_info_repository_impl.provider.dart';
import 'package:twake_chat/domain/group_info/usecases/get_group_info_usecase.dart';

part 'get_group_info_usecase.provider.g.dart';

@riverpod
GetGroupInfoUseCase getGroupInfoUseCase(Ref ref) =>
    GetGroupInfoUseCase(ref.watch(groupInfoRepositoryProvider));
