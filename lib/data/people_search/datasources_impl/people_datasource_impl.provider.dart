import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/people_search/datasources/people_datasource.dart';
import 'package:twake_chat/data/people_search/datasources_impl/people_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'people_datasource_impl.provider.g.dart';

@riverpod
PeopleDatasource peopleDatasource(Ref ref) =>
    PeopleDatasourceImpl(ref.watch(activeMatrixClientProvider));
