import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/account_data/sources/account_data_write_retry.provider.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/signed_out_archived_rooms.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.provider.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_forgetter.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_joiner.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_reader.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_watcher.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'archived_rooms_datasource_impl.provider.g.dart';

ArchivedRoomsDatasourceImpl? _activeDatasource(Ref ref) {
  final client = ref.watch(activeMatrixClientProvider);
  if (client == null) return null;
  return ArchivedRoomsDatasourceImpl(
    client,
    ref.watch(archivedRoomsSessionsProvider),
    ref.watch(accountDataWriteRetryProvider),
  );
}

@riverpod
ArchivedRoomsReader archivedRoomsReader(Ref ref) =>
    _activeDatasource(ref) ?? const SignedOutArchivedRooms();

@riverpod
ArchivedRoomJoiner archivedRoomJoiner(Ref ref) =>
    _activeDatasource(ref) ?? const SignedOutArchivedRooms();

@riverpod
ArchivedRoomForgetter archivedRoomForgetter(Ref ref) =>
    _activeDatasource(ref) ?? const SignedOutArchivedRooms();

@riverpod
ArchivedRoomsWatcher archivedRoomsWatcher(Ref ref) =>
    _activeDatasource(ref) ?? const SignedOutArchivedRooms();
