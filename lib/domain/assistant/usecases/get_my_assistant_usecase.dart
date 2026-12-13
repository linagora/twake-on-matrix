import 'package:twake_chat/domain/assistant/sources/assistant_source.dart';

class GetMyAssistantUseCase {
  const GetMyAssistantUseCase(this._source);

  final AssistantSource _source;

  Future<String?> execute() => _source.myAssistantUserId();
}
