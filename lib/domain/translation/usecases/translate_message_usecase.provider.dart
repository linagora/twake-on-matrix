import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scribe/datasources_impl/scribe_source.provider.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.provider.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';

part 'translate_message_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
TranslateMessageUseCase translateMessageUseCase(Ref ref) =>
    TranslateMessageUseCase(rewrite: ref.watch(rewriteDraftUseCaseProvider));

@Riverpod(keepAlive: true)
TranslateMessageUseCase silentTranslateMessageUseCase(Ref ref) =>
    TranslateMessageUseCase(
      rewrite: RewriteDraftUseCase(
        source: ref.watch(scribeSourceProvider),
        obtainSession: () async {
          final held = ref.read(driveSessionProvider);
          if (held == null) throw const TranslationSignInRequired();
          return held;
        },
        renewSession: () async => throw const TranslationSignInRequired(),
        currentAccount: () => ref.read(activeUserIdProvider),
      ),
    );
