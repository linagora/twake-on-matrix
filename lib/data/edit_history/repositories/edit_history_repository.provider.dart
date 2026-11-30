import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/edit_history/datasources_impl/edit_history_datasource.provider.dart';
import 'package:twake_chat/data/edit_history/repositories/edit_history_repository_impl.dart';
import 'package:twake_chat/domain/edit_history/repositories/edit_history_repository.dart';

part 'edit_history_repository.provider.g.dart';

@riverpod
EditHistoryRepository editHistoryRepository(Ref ref, Client client) =>
    EditHistoryRepositoryImpl(ref.watch(editHistoryDatasourceProvider(client)));
