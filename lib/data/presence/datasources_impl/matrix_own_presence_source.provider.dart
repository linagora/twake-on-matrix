import 'dart:math';

import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.dart';
import 'package:twake_chat/domain/presence/sources/do_not_disturb_publish_source.dart';
import 'package:twake_chat/domain/presence/sources/status_message_publish_source.dart';

part 'matrix_own_presence_source.provider.g.dart';

@riverpod
MatrixOwnPresenceSource _matrixOwnPresenceSource(Ref ref, Client client) =>
    MatrixOwnPresenceSource(client, Random());

@riverpod
DoNotDisturbPublishSource doNotDisturbPublishSource(Ref ref, Client client) =>
    ref.watch(_matrixOwnPresenceSourceProvider(client));

@riverpod
StatusMessagePublishSource statusMessagePublishSource(Ref ref, Client client) =>
    ref.watch(_matrixOwnPresenceSourceProvider(client));
