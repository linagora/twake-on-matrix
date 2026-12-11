import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_notifications/datasources/timed_mute_datasource.dart';
import 'package:twake_chat/data/room_notifications/datasources_impl/timed_mute_datasource_impl.dart';

part 'timed_mute_datasource_impl.provider.g.dart';

@riverpod
TimedMuteDatasource timedMuteDatasource(Ref ref, Client client) =>
    TimedMuteDatasourceImpl(client);
