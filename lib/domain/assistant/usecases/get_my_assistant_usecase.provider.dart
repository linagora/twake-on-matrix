import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/assistant_source.provider.dart';
import 'package:twake_chat/domain/assistant/usecases/get_my_assistant_usecase.dart';

part 'get_my_assistant_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
GetMyAssistantUseCase? getMyAssistantUseCase(Ref ref, String userId) {
  final source = ref.watch(assistantSourceProvider(userId));
  return source == null ? null : GetMyAssistantUseCase(source);
}
