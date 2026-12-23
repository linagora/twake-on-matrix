import 'dart:math';

import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.dart';
import 'package:twake_chat/data/presence/datasources/own_status_datasource.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/domain/presence/sources/do_not_disturb_publish_source.dart';

part 'matrix_own_presence_source.provider.g.dart';

@Riverpod(keepAlive: true)
StatusPresetStore statusPresetStore(Ref ref) => const StatusPresetStore();

@Riverpod(keepAlive: true)
MatrixOwnPresenceSource _matrixOwnPresenceSource(Ref ref, Client client) =>
    MatrixOwnPresenceSource(
      client,
      Random(),
      ref.watch(statusPresetStoreProvider),
    );

@riverpod
DoNotDisturbPublishSource doNotDisturbPublishSource(Ref ref, Client client) =>
    ref.watch(_matrixOwnPresenceSourceProvider(client));

@Riverpod(keepAlive: true)
OwnStatusDatasource ownStatusDatasource(Ref ref, Client client) =>
    ref.watch(_matrixOwnPresenceSourceProvider(client));
