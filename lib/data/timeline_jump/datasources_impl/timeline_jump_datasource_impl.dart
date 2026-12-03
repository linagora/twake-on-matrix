import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/timeline_jump/datasources/timeline_jump_datasource.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';
import 'package:twake_chat/domain/timeline_jump/exceptions/timeline_jump_exception.dart';

class TimelineJumpDatasourceImpl implements TimelineJumpDatasource {
  const TimelineJumpDatasourceImpl(this._maybeClient);

  final Client? _maybeClient;

  Client get _client =>
      _maybeClient ?? (throw const TimelineJumpNoClientException());

  @override
  Future<TimelineJumpHit> findFirstEventFrom({
    required String roomId,
    required DateTime from,
  }) async {
    final client = _client;
    try {
      final response = await client.getEventByTimestamp(
        roomId,
        from.millisecondsSinceEpoch,
        Direction.f,
      );
      return TimelineJumpHit(
        eventId: response.eventId,
        originServerTs: DateTime.fromMillisecondsSinceEpoch(
          response.originServerTs,
        ),
      );
    } on Exception catch (exception, stackTrace) {
      if (_isNotFound(exception)) {
        throw TimelineJumpNoEventException(roomId: roomId);
      }
      Logs().e(
        'TimelineJumpDatasourceImpl::findFirstEventFrom',
        exception,
        stackTrace,
      );
      throw TimelineJumpFailedException(roomId: roomId, cause: exception);
    }
  }

  bool _isNotFound(Exception exception) =>
      exception is MatrixException &&
      exception.error == MatrixError.M_NOT_FOUND;
}
