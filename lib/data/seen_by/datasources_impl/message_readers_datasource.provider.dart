import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/seen_by/datasources/message_readers_datasource.dart';
import 'package:twake_chat/data/seen_by/datasources_impl/message_readers_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'message_readers_datasource.provider.g.dart';

@riverpod
MessageReadersDatasource messageReadersDatasource(Ref ref) =>
    MessageReadersDatasourceImpl(ref.watch(activeMatrixClientProvider));
