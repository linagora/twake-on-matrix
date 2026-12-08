import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/deleted_chats/sources/deleted_chats_account_data.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';
import 'package:twake_chat/widgets/twake_components/twake_navigation_icon/twake_navigation_icon.dart';
import 'package:twake_chat/widgets/unread_rooms_badge.dart';

class _FakeClient extends Fake implements Client {
  @override
  final CachedStreamController<SyncUpdate> onSync = CachedStreamController();

  @override
  final List<Room> rooms = [];

  @override
  final Map<String, BasicEvent> accountData = {};
}

class _Store extends ChangeNotifier implements ThreadUnreadAccess {
  void counted() => notifyListeners();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpBadge(
  WidgetTester tester,
  Client? Function() active, {
  ThreadUnreadAccess? store,
}) => tester.pumpWidget(
  ProviderScope(
    overrides: [
      activeMatrixClientProvider.overrideWith((ref) => active()),
      threadUnreadStoreProvider.overrideWith((ref, _) => store),
    ],
    child: MaterialApp(home: UnreadRoomsBadge(filter: (_) => true)),
  ),
);

int _shownCount(WidgetTester tester) => tester
    .widget<TwakeNavigationIcon>(find.byType(TwakeNavigationIcon))
    .notificationCount;

void main() {
  testWidgets('UnreadRoomsBadge_whenActiveClientHasAnInvite_countsIt', (
    tester,
  ) async {
    // Arrange
    final client = _FakeClient();
    client.rooms.add(
      Room(
        id: '!invite:localhost',
        client: client,
        membership: Membership.invite,
      ),
    );

    // Act
    await _pumpBadge(tester, () => client);

    // Assert
    expect(_shownCount(tester), 1);
  });

  testWidgets('UnreadRoomsBadge_whenClientDroppedWhileMounted_showsNothing', (
    tester,
  ) async {
    // Arrange
    Client? active = _FakeClient();
    await _pumpBadge(tester, () => active);
    expect(find.byType(TwakeNavigationIcon), findsOneWidget);

    // Act
    active = null;
    ProviderScope.containerOf(
      tester.element(find.byType(UnreadRoomsBadge)),
    ).invalidate(activeMatrixClientProvider);
    await tester.pump();

    // Assert
    expect(tester.takeException(), isNull);
    expect(find.byType(TwakeNavigationIcon), findsNothing);
  });

  testWidgets('UnreadRoomsBadge_whenThreadCountersOfItsProviderChange_'
      'countsAgain', (tester) async {
    final client = _FakeClient();
    final store = _Store();
    await _pumpBadge(tester, () => client, store: store);
    expect(_shownCount(tester), 0);

    client.rooms.add(
      Room(
        id: '!invite:localhost',
        client: client,
        membership: Membership.invite,
      ),
    );
    store.counted();
    await tester.pump();

    expect(_shownCount(tester), 1);
  });

  testWidgets('UnreadRoomsBadge_whenAChatIsDeleted_doesNotCountIt', (
    tester,
  ) async {
    final client = _FakeClient();
    client.accountData[deletedChatsAccountDataType] = BasicEvent(
      type: deletedChatsAccountDataType,
      content: {
        '!deleted:localhost': {'before_ts': 1000},
      },
    );
    for (final id in ['!deleted:localhost', '!other:localhost']) {
      final room = Room(id: id, client: client, notificationCount: 1);
      room.lastEvent = Event(
        content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
        type: EventTypes.Message,
        eventId: '\$$id',
        senderId: '@bob:localhost',
        originServerTs: DateTime.fromMillisecondsSinceEpoch(1000),
        room: room,
      );
      client.rooms.add(room);
    }

    await _pumpBadge(tester, () => client);

    expect(_shownCount(tester), 1);
  });
}
