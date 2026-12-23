import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/delete_group/datasources/delete_group_datasource.dart';
import 'package:twake_chat/data/delete_group/datasources_impl/delete_group_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';

part 'delete_group_datasource_impl.provider.g.dart';

@riverpod
DeleteGroupDatasource deleteGroupDatasource(Ref ref) =>
    DeleteGroupDatasourceImpl(
      ref.watch(activeMatrixClientProvider),
      onForgotten: ref.watch(archivedRoomsKeeperProvider).dropForgotten,
    );
