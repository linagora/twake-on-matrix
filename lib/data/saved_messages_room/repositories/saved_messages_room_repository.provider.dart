import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages_room/datasources_impl/saved_messages_room_datasource.provider.dart';
import 'package:twake_chat/data/saved_messages_room/repositories/saved_messages_room_repository_impl.dart';
import 'package:twake_chat/domain/saved_messages_room/repositories/saved_messages_room_repository.dart';

part 'saved_messages_room_repository.provider.g.dart';

@riverpod
SavedMessagesRoomRepository savedMessagesRoomRepository(Ref ref) =>
    SavedMessagesRoomRepositoryImpl(
      ref.watch(savedMessagesRoomDatasourceProvider),
    );
