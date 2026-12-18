import 'package:twake_chat/data/room_notifications/datasources/timed_mute_datasource.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

class TimedMuteRepositoryImpl implements TimedMuteRepository {
  const TimedMuteRepositoryImpl(this._datasource);

  final TimedMuteDatasource _datasource;

  @override
  Map<String, DateTime> muteEnds() => _datasource.muteEnds();

  @override
  Future<DateTime?> muteEndOf(String roomId) => _datasource.muteEndOf(roomId);

  @override
  Future<void> notifyEveryMessage(String roomId) =>
      _datasource.notifyEveryMessage(roomId);

  @override
  Future<bool> dropMuteEnd(String roomId, {DateTime? endingAt}) =>
      _datasource.dropMuteEnd(roomId, endingAt: endingAt);

  @override
  Future<T> exclusively<T>(Future<T> Function() action) =>
      _datasource.exclusively(action);
}
