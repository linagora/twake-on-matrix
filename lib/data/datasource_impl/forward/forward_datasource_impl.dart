import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource/forward/forward_datasource.dart';
import 'package:twake_chat/domain/forward/exceptions/forward_exception.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

class ForwardDatasourceImpl implements ForwardDatasource {
  const ForwardDatasourceImpl(this._client);

  final Client? _client;

  @override
  bool isJoined(String roomId) =>
      _client?.getRoomById(roomId)?.membership == Membership.join;

  @override
  Future<void> sendMessage({
    required String roomId,
    required Map<String, Object?> content,
  }) async {
    try {
      final room = _client?.getRoomById(roomId);
      if (room == null) throw ForwardRoomNotFoundException(roomId);
      // Offline, the message stays pending in the room like a typed text.
      final send = await room.startSend(() => room.sendEvent(content));
      unawaited(_logFailure(send.done, roomId));
    } on Exception catch (e, s) {
      Logs().e('ForwardDatasourceImpl::sendMessage() failed', e, s);
      rethrow;
    }
  }

  Future<void> _logFailure(Future<String?> done, String roomId) async {
    try {
      if (await done == null) {
        Logs().w('ForwardDatasourceImpl::sendMessage(): not sent in $roomId');
      }
    } on Exception catch (e, s) {
      Logs().e(
        'ForwardDatasourceImpl::sendMessage(): not sent in $roomId',
        e,
        s,
      );
    }
  }
}
