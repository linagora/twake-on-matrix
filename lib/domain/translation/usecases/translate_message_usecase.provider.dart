import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.provider.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.dart';

part 'translate_message_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
TranslateMessageUseCase translateMessageUseCase(Ref ref) =>
    TranslateMessageUseCase(rewrite: ref.watch(rewriteDraftUseCaseProvider));
