import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/assistant/usecases/get_my_assistant_usecase.provider.dart';

part 'my_assistant_user_id_provider.g.dart';

@riverpod
Future<String?> myAssistantUserId(Ref ref, String userId) async {
  final useCase = ref.watch(getMyAssistantUseCaseProvider(userId));
  if (useCase == null) return null;
  final assistantId = await useCase.execute();
  if (ref.mounted) ref.keepAlive();
  return assistantId;
}
