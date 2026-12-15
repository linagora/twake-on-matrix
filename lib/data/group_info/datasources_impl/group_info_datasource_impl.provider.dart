import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/group_info/datasources/group_info_datasource.dart';
import 'package:twake_chat/data/group_info/datasources_impl/group_info_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'group_info_datasource_impl.provider.g.dart';

@riverpod
GroupInfoDatasource groupInfoDatasource(Ref ref) =>
    GroupInfoDatasourceImpl(ref.watch(activeMatrixClientProvider));
