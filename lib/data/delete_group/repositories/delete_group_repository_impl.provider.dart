import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/delete_group/datasources_impl/delete_group_datasource_impl.provider.dart';
import 'package:twake_chat/data/delete_group/repositories/delete_group_repository_impl.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';

part 'delete_group_repository_impl.provider.g.dart';

@riverpod
DeleteGroupRepository deleteGroupRepository(Ref ref) =>
    DeleteGroupRepositoryImpl(ref.watch(deleteGroupDatasourceProvider));
