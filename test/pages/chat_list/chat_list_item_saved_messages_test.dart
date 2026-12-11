import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/saved_messages_avatar.dart';

import 'chat_list_item_test.dart' show buildRoom, wrap;

void main() {
  const savedRoomId = '!saved:server.tld';

  setUpAll(() {
    if (!GetIt.instance.isRegistered<ResponsiveUtils>()) {
      GetIt.instance.registerSingleton(ResponsiveUtils());
    }
  });

  Future<void> show(WidgetTester tester, Room room) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savedMessagesRoomIdProvider.overrideWith(
            (ref) => Stream.value(savedRoomId),
          ),
        ],
        child: wrap(ChatListItem(room)),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Room groupRoom({required String id, String? type = NotesRoomExtension.type}) {
    final room = buildRoom(name: 'Saved messages (stored)', id: id);
    when(room.getState(EventTypes.RoomCreate)).thenReturn(
      Event(
        content: {'type': ?type},
        type: EventTypes.RoomCreate,
        eventId: '\$create',
        senderId: '@me:server.tld',
        originServerTs: DateTime(2026),
        stateKey: '',
        room: room,
      ),
    );
    when(room.isDirectChat).thenReturn(false);
    when(room.isSpace).thenReturn(false);
    when(room.joinRules).thenReturn(JoinRules.invite);
    when(room.receiptState).thenReturn(LatestReceiptState.empty());
    when(room.typingUsers).thenReturn([]);
    return room;
  }

  testWidgets('the saved messages room shows its own title and avatar', (
    tester,
  ) async {
    await show(tester, groupRoom(id: savedRoomId));

    expect(find.text('Saved messages'), findsOneWidget);
    expect(find.byType(SavedMessagesAvatar), findsOneWidget);
  });

  testWidgets('another room keeps its name and avatar', (tester) async {
    await show(tester, groupRoom(id: '!other:server.tld'));

    expect(find.text('Saved messages (stored)'), findsOneWidget);
    expect(find.byType(SavedMessagesAvatar), findsNothing);
  });

  testWidgets('a stored room of another type keeps its name and avatar', (
    tester,
  ) async {
    await show(tester, groupRoom(id: savedRoomId, type: null));

    expect(find.text('Saved messages (stored)'), findsOneWidget);
    expect(find.byType(SavedMessagesAvatar), findsNothing);
  });
}
