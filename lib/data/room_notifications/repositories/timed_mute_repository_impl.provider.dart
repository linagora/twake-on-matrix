import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/room_notifications/datasources_impl/timed_mute_datasource_impl.provider.dart';
import 'package:twake_chat/data/room_notifications/repositories/timed_mute_repository_impl.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

part 'timed_mute_repository_impl.provider.g.dart';

@riverpod
TimedMuteRepository timedMuteRepository(Ref ref, Client client) =>
    TimedMuteRepositoryImpl(ref.watch(timedMuteDatasourceProvider(client)));
