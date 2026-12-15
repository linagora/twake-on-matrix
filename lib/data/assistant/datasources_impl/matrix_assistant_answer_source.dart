import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_answer_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

class MatrixAssistantAnswerSource implements AssistantAnswerSource {
  const MatrixAssistantAnswerSource(this._client);

  final Client? _client;

  @override
  Future<({Future<void> sent})> send({
    required String roomId,
    required String text,
    required String transactionId,
  }) async {
    final room = _client?.getRoomById(roomId);
    if (room == null) throw const AssistantAnswerNotSent();
    try {
      final send = await room.startSend(
        () => room.sendTextEvent(text, txid: transactionId),
      );
      return (sent: _sent(send.done));
    } catch (error, stackTrace) {
      throw _notSent(error, stackTrace);
    }
  }

  Future<void> _sent(Future<String?> done) async {
    final String? eventId;
    try {
      eventId = await done;
    } catch (error, stackTrace) {
      throw _notSent(error, stackTrace);
    }
    if (eventId == null) throw const AssistantAnswerNotSent();
  }

  AssistantAnswerNotSent _notSent(Object error, StackTrace stackTrace) {
    Logs().w('Assistant answer not sent', error, stackTrace);
    return const AssistantAnswerNotSent();
  }
}
