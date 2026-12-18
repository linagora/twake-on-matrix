import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_prompt.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/scribe/exceptions/scribe_exception.dart';
import 'package:twake_chat/domain/scribe/sources/scribe_source.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.dart';
import 'package:twake_chat/domain/translation/entities/message_translation.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.dart';

class _Source implements ScribeSource {
  final calls = <({ScribePrompt prompt, String draft})>[];

  @override
  Future<String> rewrite({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required ScribePrompt prompt,
    required String draft,
  }) async {
    calls.add((prompt: prompt, draft: draft));
    return 'Hello';
  }
}

const _clearRoom = ScribeRoom(
  isEncrypted: false,
  isDirect: false,
  scribeEnabled: false,
);

TranslatableMessage _messageWith({bool isOwn = false}) => TranslatableMessage(
  eventId: r'$e',
  text: 'Bonjour',
  isOwn: isOwn,
  kind: MessageTextKind.text,
);

void main() {
  final session = DriveSession(
    idToken: DriveIdToken(value: 'id', expiresAt: DateTime.utc(2100)),
    platformUrl: Uri.parse('https://alice.twake.example'),
  );
  late _Source source;
  late TranslateMessageUseCase useCase;

  setUp(() {
    source = _Source();
    useCase = TranslateMessageUseCase(
      rewrite: RewriteDraftUseCase(
        source: source,
        obtainSession: () async => session,
        renewSession: () async => session,
        currentAccount: () => '@alice:example.com',
      ),
    );
  });

  test('sends the text with the prompt of the language', () async {
    final translation = await useCase.execute(
      room: _clearRoom,
      message: _messageWith(),
      language: TranslationLanguage.english,
    );

    expect(source.calls, [
      (prompt: ScribePrompt.translateEnglish, draft: 'Bonjour'),
    ]);
    expect(
      translation,
      const MessageTranslation(
        eventId: r'$e',
        sourceText: 'Bonjour',
        language: TranslationLanguage.english,
        text: 'Hello',
      ),
    );
  });

  test('refuses an own message without calling the Scribe', () async {
    await expectLater(
      useCase.execute(
        room: _clearRoom,
        message: _messageWith(isOwn: true),
        language: TranslationLanguage.english,
      ),
      throwsA(isA<TranslationNotAllowed>()),
    );
    expect(source.calls, isEmpty);
  });

  test('refuses an encrypted direct room', () async {
    await expectLater(
      useCase.execute(
        room: const ScribeRoom(
          isEncrypted: true,
          isDirect: true,
          scribeEnabled: true,
        ),
        message: _messageWith(),
        language: TranslationLanguage.english,
      ),
      throwsA(isA<ScribeNotOffered>()),
    );
    expect(source.calls, isEmpty);
  });

  test('allows an encrypted group whose owner turned Scribe on', () async {
    await useCase.execute(
      room: const ScribeRoom(
        isEncrypted: true,
        isDirect: false,
        scribeEnabled: true,
      ),
      message: _messageWith(),
      language: TranslationLanguage.french,
    );

    expect(source.calls, hasLength(1));
  });
}
