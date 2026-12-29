import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/data/direct_chat/datasources_impl/direct_chat_datasource_impl.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_room_list_extension.dart';

const _me = '@me:example.org';
const _bob = '@bob:example.org';
const _left = '!left:example.org';
const _fresh = '!fresh:example.org';

class _Client extends Client {
  _Client(DatabaseApi database)
    : super(
        'left_direct_chat_test',
        database: database,
        syncFilter: Filter(room: RoomFilter(includeLeave: true)),
      );

  final joins = <String>[];

  @override
  String? get userID => _me;

  @override
  Future<CachedProfileInformation> getUserProfile(
    String userId, {
    Duration timeout = const Duration(seconds: 30),
    Duration maxCacheAge = const Duration(days: 1),
  }) async => CachedProfileInformation.fromProfile(
    ProfileInformation(),
    outdated: false,
    updated: DateTime(2026),
  );

  @override
  Future<String> createRoom({
    Map<String, Object?>? creationContent,
    List<StateEvent>? initialState,
    List<String>? invite,
    List<Invite3pid>? invite3pid,
    bool? isDirect,
    String? name,
    Map<String, Object?>? powerLevelContentOverride,
    CreateRoomPreset? preset,
    String? roomAliasName,
    String? roomVersion,
    String? topic,
    Visibility? visibility,
  }) async => _fresh;

  @override
  Future<SyncUpdate> waitForRoomInSync(
    String roomId, {
    bool join = false,
    bool invite = false,
    bool leave = false,
  }) async {
    final update = _joined(roomId);
    await handleSync(update);
    return update;
  }

  @override
  Future<String> joinRoomById(
    String roomId, {
    String? reason,
    ThirdPartySigned? thirdPartySigned,
    List<String>? via,
  }) async {
    joins.add(roomId);
    return roomId;
  }

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> body,
  ) => handleSync(_accountData(type, body));
}

SyncUpdate _accountData(String type, Map<String, Object?> content) =>
    SyncUpdate(
      nextBatch: '',
      accountData: [BasicEvent(type: type, content: content)],
    );

MatrixEvent _member(String userId, String membership, {String? previously}) =>
    MatrixEvent(
      type: EventTypes.RoomMember,
      eventId: '\$$userId$membership',
      senderId: userId,
      stateKey: userId,
      originServerTs: DateTime(2026),
      content: {'membership': membership},
      unsigned: previously == null
          ? null
          : {
              'prev_content': {'membership': previously},
            },
    );

SyncUpdate _joined(String roomId) => SyncUpdate(
  nextBatch: '',
  rooms: RoomsUpdate(
    join: {
      roomId: JoinedRoomUpdate(
        summary: RoomSummary.fromJson({
          'm.heroes': [_bob],
          'm.joined_member_count': 2,
          'm.invited_member_count': 0,
        }),
        state: [_member(_me, 'join'), _member(_bob, 'join')],
      ),
    },
  ),
);

SyncUpdate _departed(String roomId) => SyncUpdate(
  nextBatch: '',
  rooms: RoomsUpdate(
    leave: {
      roomId: LeftRoomUpdate(
        timeline: TimelineUpdate(
          events: [_member(_me, 'leave', previously: 'join')],
        ),
      ),
    },
  ),
);

SyncUpdate _invitedBackBy(String userId, String roomId) => SyncUpdate(
  nextBatch: '',
  rooms: RoomsUpdate(
    invite: {
      roomId: InvitedRoomUpdate(
        inviteState: [
          StrippedStateEvent(
            type: EventTypes.RoomMember,
            senderId: userId,
            stateKey: _me,
            content: {'membership': 'invite'},
          ),
        ],
      ),
    },
  ),
);

void main() {
  late MatrixSdkDatabase database;
  late _Client client;
  late DirectChatDatasourceImpl directChats;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await MatrixSdkDatabase.init(
      'left_direct_chat_test',
      database: await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      ),
      sqfliteFactory: databaseFactoryFfi,
    );
    client = _Client(database);
    directChats = DirectChatDatasourceImpl(client);
    await client.handleSync(
      _accountData('m.direct', {
        _bob: [_left],
      }),
    );
    await client.handleSync(_joined(_left));
    expect(directChats.findDirectChat(contactMxId: _bob), _left);
    await client.handleSync(_departed(_left));
  });

  tearDown(() => database.close());

  Future<void> restart() async {
    final stored = await database.getRoomList(client);
    client.rooms
      ..clear()
      ..addAll(stored);
  }

  Future<List<String>> archivedDirectChats() async => [
    for (final entry in await ArchivedRoomsDatasourceImpl(
      client,
      ArchivedRoomsSessions(),
    ).readLeftRooms())
      if (entry.isDirect) entry.roomId,
  ];

  test('is in the archive and not in the chat list', () async {
    expect(client.listedRooms, isEmpty);
    expect(await archivedDirectChats(), [_left]);
  });

  test('is in the archive and not in the chat list after a restart', () async {
    await restart();

    expect(client.listedRooms, isEmpty);
    expect(await archivedDirectChats(), [_left]);
  });

  test('is not found as a chat with the person', () {
    expect(directChats.findDirectChat(contactMxId: _bob), isNull);
    expect(directChats.findGoneDirectChat(contactMxId: _bob), isNull);
  });

  test('a new chat with the person is another room', () async {
    final roomId = await directChats.createDirectChat(contactMxId: _bob);

    expect(roomId, _fresh);
    expect(client.joins, isEmpty);
    expect(client.listedRooms.map((room) => room.id), [_fresh]);
    expect(directChats.findDirectChat(contactMxId: _bob), _fresh);
    expect(await archivedDirectChats(), [_left]);
  });

  test('an invitation back to it is not joined by a new chat', () async {
    await client.handleSync(_invitedBackBy(_bob, _left));

    expect(directChats.findDirectChat(contactMxId: _bob), isNull);
    expect(await archivedDirectChats(), isEmpty);

    final roomId = await directChats.createDirectChat(contactMxId: _bob);

    expect(roomId, _fresh);
    expect(client.joins, isEmpty);
    expect(client.getRoomById(_left)?.membership, Membership.invite);
  });
}
