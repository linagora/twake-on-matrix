import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_source.dart';
import 'package:twake_chat/domain/assistant/usecases/get_my_assistant_usecase.dart';

class _Source implements AssistantSource {
  _Source(this.answer);

  final Future<String?> Function() answer;

  @override
  Future<String?> myAssistantUserId() => answer();
}

void main() {
  test('gives the assistant of the account', () async {
    final useCase = GetMyAssistantUseCase(
      _Source(() async => '@bot:example.com'),
    );

    expect(await useCase.execute(), '@bot:example.com');
  });

  test('gives no assistant when the account has none', () async {
    final useCase = GetMyAssistantUseCase(_Source(() async => null));

    expect(await useCase.execute(), isNull);
  });

  test('lets an unavailable assistant service through', () async {
    final useCase = GetMyAssistantUseCase(
      _Source(() async => throw const AssistantUnavailable()),
    );

    await expectLater(useCase.execute(), throwsA(isA<AssistantUnavailable>()));
  });
}
