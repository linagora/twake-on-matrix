import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source_impl.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/assistant_request/widgets/assistant_request_card.dart';

import 'assistant_request_card_unencrypted_test.mocks.dart';

const _me = '@me:example.com';
const _roomId = '!room:example.com';

MockClient _clientWithStandingRequest({required bool encrypted}) {
  final client = MockClient();
  final room = MockRoom();
  when(client.userID).thenReturn(_me);
  when(client.getRoomById(_roomId)).thenReturn(room);
  when(client.onSync).thenReturn(CachedStreamController<SyncUpdate>());
  when(
    client.onLoginStateChanged,
  ).thenReturn(CachedStreamController<LoginState>());
  when(client.database).thenReturn(MockDatabaseApi());
  when(room.client).thenReturn(client);
  when(room.encrypted).thenReturn(encrypted);
  when(room.states).thenReturn({
    'app.twake.chat.assistant_request': {
      '@asker:example.com': Event(
        type: 'app.twake.chat.assistant_request',
        stateKey: '@asker:example.com',
        senderId: '@asker:example.com',
        eventId: r'$request',
        originServerTs: DateTime.fromMillisecondsSinceEpoch(2000),
        content: {'assistant_id': '@hermes:example.com', 'requested': true},
        room: room,
      ),
    },
  });
  return client;
}

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<DatabaseApi>(),
])
void main() {
  Future<void> pumpCardOf(
    WidgetTester tester, {
    required bool encrypted,
  }) async {
    final client = _clientWithStandingRequest(encrypted: encrypted);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          assistantConsentSourceProvider.overrideWithValue(
            AssistantConsentSourceImpl(
              [client],
              saves: RoomSendQueueService(),
              reader: const RoomAssistantConsentReader(),
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: AssistantRequestCard(
              userId: _me,
              roomId: _roomId,
              displayNameOf: (_) => 'Alice',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('an encrypted room shows the card of a standing request', (
    tester,
  ) async {
    await pumpCardOf(tester, encrypted: true);

    expect(
      find.byKey(const ValueKey('assistant_request_card')),
      findsOneWidget,
    );
  });

  testWidgets('an unencrypted room never shows the card', (tester) async {
    await pumpCardOf(tester, encrypted: false);

    expect(find.byKey(const ValueKey('assistant_request_card')), findsNothing);
  });
}
