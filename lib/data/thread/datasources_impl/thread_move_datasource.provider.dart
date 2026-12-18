import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/thread/datasources/thread_move_datasource.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_move_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'thread_move_datasource.provider.g.dart';

@riverpod
ThreadMoveDatasource threadMoveDatasource(Ref ref) =>
    ThreadMoveDatasourceImpl(ref.watch(activeMatrixClientProvider));
