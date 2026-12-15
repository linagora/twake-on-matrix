import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_assistant_answer_source.provider.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

class _Account extends Fake implements Client {
  _Account(this.userID);

  @override
  final String userID;

  final askedRooms = <String>[];

  @override
  Room? getRoomById(String id) {
    askedRooms.add(id);
    return null;
  }
}

class _Accounts extends AccountClients {
  _Accounts(this.clients);

  final List<Client> clients;

  @override
  List<Client> build() => clients;
}

void main() {
  test('answers with the client of the account that was asked', () async {
    final first = _Account('@first:example.com');
    final second = _Account('@second:example.com');
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        accountClientsProvider.overrideWith(() => _Accounts([first, second])),
      ],
    );

    await expectLater(
      container
          .read(assistantAnswerSourceProvider(second.userID))
          .send(
            roomId: '!room:example.com',
            text: 'yes',
            transactionId: 'answer',
          ),
      throwsA(isA<AssistantAnswerNotSent>()),
    );

    expect(second.askedRooms, ['!room:example.com']);
    expect(first.askedRooms, isEmpty);
  });
}
