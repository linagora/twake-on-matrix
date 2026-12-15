import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import 'assistant_consent_source_provider_test.mocks.dart';

class _Accounts extends AccountClients {
  _Accounts(this.clients);

  final List<Client> clients;

  @override
  List<Client> build() => clients;
}

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<Room>()])
void main() {
  const me = '@me:example.com';
  const roomId = '!dm:example.com';
  const consentType = AssistantConsentContent.consentType;
  const first = '@hermes_first:example.com';
  const second = '@hermes_second:example.com';

  test('two answers made through separate reads of the source provider are '
      'saved one after the other and keep each other', () async {
    final client = MockClient();
    final room = MockRoom();
    when(client.userID).thenReturn(me);
    when(client.isLogged()).thenReturn(true);
    when(client.getRoomById(roomId)).thenReturn(room);
    when(room.client).thenReturn(client);
    when(room.canChangeStateEvent(consentType)).thenReturn(true);
    final firstRead = Completer<Map<String, Object?>>();
    when(
      client.getRoomStateWithKey(roomId, consentType, me, format: Format.event),
    ).thenAnswer((_) => firstRead.future);
    when(client.setRoomStateWithKey(roomId, consentType, me, any)).thenAnswer((
      invocation,
    ) async {
      final written = invocation.positionalArguments[3] as Map<String, Object?>;
      when(
        client.getRoomStateWithKey(
          roomId,
          consentType,
          me,
          format: Format.event,
        ),
      ).thenAnswer(
        (_) async => {
          'type': consentType,
          'sender': me,
          'state_key': me,
          'origin_server_ts': 8000,
          'content': written,
        },
      );
      return '\$written';
    });
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        accountClientsProvider.overrideWith(() => _Accounts([client])),
      ],
    );

    Future<void> answer(String assistantId) => container
        .read(assistantConsentSourceProvider)
        .saveAnswer(
          userId: me,
          roomId: roomId,
          assistantId: assistantId,
          accepted: true,
        );

    final firstAnswer = answer(first);
    await pumpEventQueue();
    final secondAnswer = answer(second);
    await pumpEventQueue();
    firstRead.completeError(
      MatrixException.fromJson({'errcode': 'M_NOT_FOUND', 'error': 'none'}),
    );
    await Future.wait([firstAnswer, secondAnswer]);

    final written = verify(
      client.setRoomStateWithKey(roomId, consentType, me, captureAny),
    ).captured;
    expect(
      ((written.last as Map<String, Object?>)['answers'] as Map).keys,
      unorderedEquals([first, second]),
    );
  });
}
