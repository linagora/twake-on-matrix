import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages_room/datasources/saved_messages_room_datasource.dart';
import 'package:twake_chat/data/saved_messages_room/datasources_impl/saved_messages_room_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';

part 'saved_messages_room_datasource.provider.g.dart';

@riverpod
SavedMessagesRoomDatasource savedMessagesRoomDatasource(Ref ref) =>
    SavedMessagesRoomDatasourceImpl(
      ref.watch(activeMatrixClientProvider),
      onForgotten: ref.watch(archivedRoomsKeeperProvider).dropForgotten,
    );
