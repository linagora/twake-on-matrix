import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_answer_source.dart';

class MatrixAssistantAnswerSource implements AssistantAnswerSource {
  const MatrixAssistantAnswerSource(this._client);

  final Client? _client;

  @override
  Future<void> send({
    required String roomId,
    required String text,
    required String transactionId,
  }) async {
    final room = _client?.getRoomById(roomId);
    if (room == null) throw const AssistantAnswerNotSent();
    final String? eventId;
    try {
      eventId = await room.sendTextEvent(text, txid: transactionId);
    } on Exception catch (error, stackTrace) {
      Logs().w('Assistant answer not sent', error, stackTrace);
      throw const AssistantAnswerNotSent();
    }
    if (eventId == null) throw const AssistantAnswerNotSent();
  }
}
