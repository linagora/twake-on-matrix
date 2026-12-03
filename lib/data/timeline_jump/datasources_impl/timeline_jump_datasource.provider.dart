import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/timeline_jump/datasources/timeline_jump_datasource.dart';
import 'package:twake_chat/data/timeline_jump/datasources_impl/timeline_jump_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'timeline_jump_datasource.provider.g.dart';

@riverpod
TimelineJumpDatasource timelineJumpDatasource(Ref ref) =>
    TimelineJumpDatasourceImpl(ref.watch(activeMatrixClientProvider));
