import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/group_info/datasources_impl/group_info_datasource_impl.provider.dart';
import 'package:twake_chat/data/group_info/repositories/group_info_repository_impl.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';

part 'group_info_repository_impl.provider.g.dart';

@riverpod
GroupInfoRepository groupInfoRepository(Ref ref) =>
    GroupInfoRepositoryImpl(ref.watch(groupInfoDatasourceProvider));
