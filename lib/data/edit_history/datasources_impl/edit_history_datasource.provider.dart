import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/edit_history/datasources/edit_history_datasource.dart';
import 'package:twake_chat/data/edit_history/datasources_impl/edit_history_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'edit_history_datasource.provider.g.dart';

@riverpod
EditHistoryDatasource editHistoryDatasource(Ref ref) =>
    EditHistoryDatasourceImpl(ref.watch(activeMatrixClientProvider));
