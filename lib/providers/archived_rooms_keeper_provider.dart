import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/account_data/sources/account_data_write_retry.provider.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_keeper.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'archived_rooms_keeper_provider.g.dart';

@Riverpod(keepAlive: true)
ArchivedRoomsKeeper archivedRoomsKeeper(Ref ref) {
  final sessions = ref.watch(archivedRoomsSessionsProvider);
  final retry = ref.watch(accountDataWriteRetryProvider);
  final keeper = ArchivedRoomsKeeper(
    (client) => ArchivedRoomsDatasourceImpl(client, sessions, retry),
  );
  ref.onDispose(() => unawaited(keeper.dispose()));
  ref.listen(
    accountClientsProvider,
    (previous, clients) =>
        unawaited(keeper.watch(clients, catchUp: previous == null)),
    fireImmediately: true,
  );
  return keeper;
}
