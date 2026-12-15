import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/meeting/datasources/room_meetings_datasource.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'room_meetings_datasource_impl.provider.g.dart';

@riverpod
DateTime Function() roomMeetingsClock(Ref ref) => DateTime.now;

@riverpod
Random roomMeetingsRandom(Ref ref) => Random();

@riverpod
RoomMeetingsDatasource roomMeetingsDatasource(Ref ref) =>
    RoomMeetingsDatasourceImpl(
      ref.watch(activeMatrixClientProvider),
      clock: ref.watch(roomMeetingsClockProvider),
      random: ref.watch(roomMeetingsRandomProvider),
    );
