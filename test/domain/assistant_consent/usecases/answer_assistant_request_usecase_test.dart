import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/exceptions/assistant_consent_exception.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/domain/assistant_consent/usecases/answer_assistant_request_usecase.dart';

typedef _Saved = ({
  String userId,
  String roomId,
  String assistantId,
  bool accepted,
});

class _Source implements AssistantConsentSource {
  _Source({this.failure});

  final AssistantConsentException? failure;
  final saved = <_Saved>[];

  @override
  Stream<AssistantConsent> watchConsent({
    required String userId,
    required String roomId,
  }) => const Stream.empty();

  @override
  Future<void> loadStoredConsent({
    required String userId,
    required String roomId,
  }) async {}

  @override
  Future<void> saveAnswer({
    required String userId,
    required String roomId,
    required String assistantId,
    required bool accepted,
  }) async {
    saved.add((
      userId: userId,
      roomId: roomId,
      assistantId: assistantId,
      accepted: accepted,
    ));
    if (failure case final failure?) throw failure;
  }
}

void main() {
  const me = '@me:example.com';
  const roomId = '!dm:example.com';
  const assistantId = '@hermes:example.com';

  Future<void> answer(_Source source, {required bool accepted}) =>
      AnswerAssistantRequestUseCase(source).execute(
        userId: me,
        roomId: roomId,
        assistantId: assistantId,
        accepted: accepted,
      );

  for (final accepted in [true, false]) {
    test(
      'saves the answer accepted=$accepted of the user in the room',
      () async {
        final source = _Source();

        await answer(source, accepted: accepted);

        expect(source.saved, [
          (
            userId: me,
            roomId: roomId,
            assistantId: assistantId,
            accepted: accepted,
          ),
        ]);
      },
    );
  }

  test(
    'a save the server forbids fails with the same typed exception',
    () async {
      final source = _Source(failure: const AssistantConsentAnswerForbidden());

      await expectLater(
        answer(source, accepted: true),
        throwsA(isA<AssistantConsentAnswerForbidden>()),
      );
    },
  );
}
