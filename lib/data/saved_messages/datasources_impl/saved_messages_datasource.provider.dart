import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages/datasources/saved_message_items_datasource.dart';
import 'package:twake_chat/data/saved_messages/datasources/saved_messages_datasource.dart';
import 'package:twake_chat/data/saved_messages/datasources_impl/saved_message_items_datasource_impl.dart';
import 'package:twake_chat/data/saved_messages/datasources_impl/saved_messages_datasource_impl.dart';
import 'package:twake_chat/data/saved_messages/sources/saved_messages_sessions.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'saved_messages_datasource.provider.g.dart';

@riverpod
SavedMessagesDatasource savedMessagesDatasource(Ref ref) =>
    SavedMessagesDatasourceImpl(
      ref.watch(activeMatrixClientProvider),
      ref.watch(savedMessagesSessionsProvider),
    );

@riverpod
SavedMessageItemsDatasource savedMessageItemsDatasource(Ref ref) =>
    SavedMessageItemsDatasourceImpl(ref.watch(activeMatrixClientProvider));
