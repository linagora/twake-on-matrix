import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/seen_by/datasources_impl/message_readers_datasource_impl.dart';
import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/domain/seen_by/entities/message_receipts.dart';
import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';
import 'package:twake_chat/domain/seen_by/exceptions/seen_by_exception.dart';

import 'message_readers_datasource_impl_test.mocks.dart';

class _MessageReadersHarness {
  _MessageReadersHarness() : this._(MockClient(), MockDatabaseApi());

  _MessageReadersHarness._(this.client, this.database)
    : room = Room(id: roomId, client: client) {
    when(client.getRoomById(roomId)).thenReturn(room);
    when(client.userID).thenReturn(ownUserId);
    when(client.ignoredUsers).thenReturn([ignored]);
    when(client.database).thenReturn(database);
    when(client.onRoomState).thenReturn(CachedStreamController());
    when(database.getEventIdList(room)).thenAnswer((_) async => storedOrder);
    setMembers({userA: joined, userB: joined, userC: joined});
  }

  static const roomId = '!room:example.com';
  static const ownUserId = '@me:example.com';
  static const sender = '@sender:example.com';
  static const ignored = '@ignored:example.com';
  static const left = '@left:example.com';
  static const banned = '@banned:example.com';
  static const userA = '@a:example.com';
  static const userB = '@b:example.com';
  static const userC = '@c:example.com';
  static const notLoaded = '@x:example.com';
  static const newest = r'$newest';
  static const target = r'$target';
  static const older = r'$older';
  static const threadRoot = r'$root';
  static const storedOrder = [newest, target, older];
  static const readTs = 1000;
  static const joined = <String, dynamic>{'membership': 'join'};

  static final readAt = DateTime.fromMillisecondsSinceEpoch(readTs);

  final MockClient client;

  final MockDatabaseApi database;

  final Room room;

  MessageReadersDatasourceImpl get datasource =>
      MessageReadersDatasourceImpl(client);

  LatestReceiptStateForTimeline _timeline(Map<String, String> eventIdByUser) =>
      LatestReceiptStateForTimeline(
        ownPrivate: null,
        ownPublic: null,
        latestOwnReceipt: null,
        otherUsers: eventIdByUser.map(
          (userId, eventId) =>
              MapEntry(userId, LatestReceiptStateData(eventId, readTs)),
        ),
      );

  void setReceipts({
    Map<String, String> global = const {},
    Map<String, String> mainThread = const {},
    Map<String, String> inThreadRoot = const {},
  }) {
    room.receiptState = LatestReceiptState(
      global: _timeline(global),
      mainThread: mainThread.isEmpty ? null : _timeline(mainThread),
      byThread: {threadRoot: _timeline(inThreadRoot)},
    );
  }

  void setMembers(Map<String, Map<String, dynamic>> contentByUser) {
    room.states[EventTypes.RoomMember] = contentByUser.map(
      (userId, content) => MapEntry(
        userId,
        Event(
          eventId: '\$member_$userId',
          senderId: userId,
          stateKey: userId,
          type: EventTypes.RoomMember,
          content: content,
          originServerTs: DateTime.fromMillisecondsSinceEpoch(0),
          room: room,
        ),
      ),
    );
  }

  SeenByMessage message({String? threadRootId}) => SeenByMessage(
    roomId: roomId,
    eventId: target,
    senderId: sender,
    threadRootId: threadRootId,
  );

  Future<MessageReceipts> receiptsOf({
    String? threadRootId,
    List<String> loaded = const [],
  }) => datasource.receiptsOf(
    message(threadRootId: threadRootId),
    loadedEventIdsNewestFirst: loaded,
  );

  Future<List<MessageReader>> readersOf(List<String> userIds) =>
      datasource.readersOf(roomId, [
        for (final userId in userIds)
          ReadReceipt(userId: userId, eventId: newest, readAt: readAt),
      ]);

  Future<void> expectScope({
    String? threadRootId,
    required Set<String> expected,
  }) async {
    setReceipts(
      global: {userC: newest},
      mainThread: {userA: newest},
      inThreadRoot: {userB: newest},
    );

    final receipts = await receiptsOf(threadRootId: threadRootId);

    expect(receipts.receiptsInScope.map((r) => r.userId).toSet(), expected);
  }

  Future<void> expectRoomNotFound(Future<Object?> Function() call) =>
      expectLater(
        call(),
        throwsA(
          isA<SeenByRoomNotFoundException>().having(
            (e) => e.roomId,
            'roomId',
            roomId,
          ),
        ),
      );

  Future<void> listsAReaderWithNameAvatarAndReadTime() async {
    setMembers({
      userA: {
        'membership': 'join',
        'displayname': 'Alice',
        'avatar_url': 'mxc://x/a',
      },
    });

    expect(await readersOf([userA]), [
      MessageReader(
        userId: userA,
        displayName: 'Alice',
        avatarUri: Uri.parse('mxc://x/a'),
        readAt: readAt,
      ),
    ]);
    verifyNever(client.getRoomStateWithKey(any, any, any));
  }

  Future<void> asksTheServerForAMemberNotLoaded() async {
    when(
      client.getRoomStateWithKey(roomId, EventTypes.RoomMember, notLoaded),
    ).thenAnswer((_) async => {'membership': 'join', 'displayname': 'Xavier'});

    final readers = await readersOf([notLoaded]);

    expect(readers.single.displayName, 'Xavier');
    verify(
      client.getRoomStateWithKey(roomId, EventTypes.RoomMember, notLoaded),
    ).called(1);
  }

  Future<void> fallsBackToTheLocalProfileWhenTheLookupFails() async {
    var lookups = 0;
    when(database.getUser(notLoaded, room)).thenAnswer((_) async {
      if (lookups++ == 0) throw Exception('store unavailable');
      return null;
    });
    when(
      client.getRoomStateWithKey(roomId, EventTypes.RoomMember, notLoaded),
    ).thenAnswer((_) async => {'membership': 'join'});

    final readers = await readersOf([notLoaded]);

    expect(readers.single.userId, notLoaded);
    expect(readers.single.readAt, readAt);
  }

  Future<void> excludesOwnSenderIgnoredLeftAndBannedUsers() async {
    setReceipts(
      global: {
        sender: newest,
        ignored: newest,
        left: newest,
        banned: newest,
        userA: newest,
      },
    );
    setMembers({
      userA: joined,
      left: {'membership': 'leave'},
      banned: {'membership': 'ban'},
    });

    final receipts = await receiptsOf();

    expect(receipts.excludedUserIds, {
      ownUserId,
      sender,
      ignored,
      left,
      banned,
    });
  }

  Future<void> usesTheLoadedOrderWhenItHoldsTheMessage() async {
    setReceipts();

    final receipts = await receiptsOf(loaded: [target, older]);

    expect(receipts.eventIdsNewestFirst, [target, older]);
    verifyNever(database.getEventIdList(any));
  }

  Future<void> fallsBackToTheStoredOrder() async {
    setReceipts();

    final receipts = await receiptsOf(loaded: [newest]);

    expect(receipts.eventIdsNewestFirst, storedOrder);
  }

  Future<void> failedEventOrderGivesNoOrder() async {
    when(database.getEventIdList(room)).thenThrow(Exception());
    setReceipts();

    final receipts = await receiptsOf();

    expect(receipts.eventIdsNewestFirst, isEmpty);
  }

  Future<void> unknownRoomThrows() {
    when(client.getRoomById(roomId)).thenReturn(null);
    return expectRoomNotFound(() => receiptsOf());
  }

  Future<void> unknownRoomThrowsForReaders() {
    when(client.getRoomById(roomId)).thenReturn(null);
    return expectRoomNotFound(() => readersOf([userA]));
  }

  Future<void> noActiveClientThrows() => expectRoomNotFound(
    () => const MessageReadersDatasourceImpl(null).receiptsOf(message()),
  );
}

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<DatabaseApi>()])
void main() {
  late _MessageReadersHarness harness;

  setUp(() => harness = _MessageReadersHarness());

  test(
    'lists a reader with name, avatar and read time',
    () => harness.listsAReaderWithNameAvatarAndReadTime(),
  );
  test(
    'readersOf asks the server for a member that is not loaded',
    () => harness.asksTheServerForAMemberNotLoaded(),
  );
  test(
    'readersOf keeps a reader when the member lookup fails',
    () => harness.fallsBackToTheLocalProfileWhenTheLookupFails(),
  );
  test(
    'excludes me, the sender, ignored, left and banned users',
    () => harness.excludesOwnSenderIgnoredLeftAndBannedUsers(),
  );
  test(
    'a thread reply is in the scope of global and its thread receipts',
    () => harness.expectScope(
      threadRootId: _MessageReadersHarness.threadRoot,
      expected: {_MessageReadersHarness.userB, _MessageReadersHarness.userC},
    ),
  );
  test(
    'a main-timeline message is in the scope of global and main thread',
    () => harness.expectScope(
      expected: {_MessageReadersHarness.userA, _MessageReadersHarness.userC},
    ),
  );
  test(
    'uses the loaded timeline order when it holds the message',
    () => harness.usesTheLoadedOrderWhenItHoldsTheMessage(),
  );
  test(
    'falls back to the stored order when the loaded timeline lacks the message',
    () => harness.fallsBackToTheStoredOrder(),
  );
  test(
    'a failed stored-order read gives no order',
    () => harness.failedEventOrderGivesNoOrder(),
  );
  test(
    'an unknown room throws SeenByRoomNotFoundException',
    () => harness.unknownRoomThrows(),
  );
  test(
    'readersOf in an unknown room throws SeenByRoomNotFoundException',
    () => harness.unknownRoomThrowsForReaders(),
  );
  test(
    'no active client throws SeenByRoomNotFoundException',
    () => harness.noActiveClientThrows(),
  );
}
