import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_subtitle.dart';

import 'chat_list_item_subtitle_assistant_request_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<Room>()])
void main() {
  const me = '@me:example.com';
  const asker = '@asker:example.com';

  late MockClient client;
  late MockRoom room;
  late Map<String, Map<String, StrippedStateEvent>> states;

  setUp(() {
    client = MockClient();
    room = MockRoom();
    states = {};
    when(client.userID).thenReturn(me);
    when(room.id).thenReturn('!group:example.com');
    when(room.client).thenReturn(client);
    when(room.encrypted).thenReturn(true);
    when(room.states).thenAnswer((_) => states);
    when(room.membership).thenReturn(Membership.join);
    when(room.pushRuleState).thenReturn(PushRuleState.notify);
    when(room.typingUsers).thenAnswer((_) => <User>[]);
  });

  void askFromAnotherMember() => states[AssistantConsentContent.requestType] = {
    asker: Event(
      type: AssistantConsentContent.requestType,
      stateKey: asker,
      senderId: asker,
      eventId: r'$request',
      originServerTs: DateTime.fromMillisecondsSinceEpoch(2000),
      content: {'assistant_id': '@hermes:example.com', 'requested': true},
      room: room,
    ),
  };

  Event myLastMessage() => Event(
    type: EventTypes.Message,
    senderId: me,
    eventId: r'$mine',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(3000),
    content: {'msgtype': MessageTypes.Text, 'body': 'hello'},
    room: room,
  );

  Future<void> pumpRow(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: ChatListItemSubtitle(
            room: room,
            previewResult: RoomPreviewFound(myLastMessage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a request waiting for me shows the @ after my own message', (
    tester,
  ) async {
    askFromAnotherMember();

    await pumpRow(tester);

    expect(find.text('@'), findsOneWidget);
    expect(find.byType(SeenByRow), findsNothing);
  });

  testWidgets('my own last message without a request shows who saw it', (
    tester,
  ) async {
    await pumpRow(tester);

    expect(find.text('@'), findsNothing);
    expect(find.byType(SeenByRow), findsOneWidget);
  });
}
