import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/data/direct_chat/datasources_impl/direct_chat_datasource_impl.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/create_direct_chat_exception.dart';

class _FakeSummary extends Fake implements RoomSummary {
  _FakeSummary(this.mJoinedMemberCount);

  @override
  final int? mJoinedMemberCount;
}

class _FakeRoom extends Fake implements Room {
  _FakeRoom({
    required this.id,
    this.membership = Membership.join,
    this.peer = '@alice:server',
    this.abandoned = false,
    this.joinedAfterJoin = true,
    this.joinedCount = 2,
    this.creation = const {},
  });

  @override
  final String id;
  @override
  Membership membership;
  final String? peer;
  final bool abandoned;
  final bool joinedAfterJoin;
  final int joinedCount;
  final Map<String, Object?>? creation;
  bool joinCalled = false;

  @override
  StrippedStateEvent? getState(String typeKey, [String stateKey = '']) {
    final content = creation;
    if (typeKey != EventTypes.RoomCreate || content == null) return null;
    return StrippedStateEvent(
      type: typeKey,
      content: content,
      senderId: '@me:server',
      stateKey: stateKey,
    );
  }

  @override
  bool get isAbandonedDMRoom => abandoned;
  @override
  bool get isDirectChat => true;
  @override
  String? get directChatMatrixID => peer;
  @override
  RoomSummary get summary => _FakeSummary(joinedCount);
  @override
  List<User> getParticipants([List<Membership>? membershipFilter]) => [];

  @override
  Future<void> join({bool leaveIfNotFound = true}) async {
    joinCalled = true;
    if (joinedAfterJoin) membership = Membership.join;
  }
}

class _FakeClient extends Fake implements Client {
  Object? profileError;
  Object? syncError;
  Object? createError;
  bool registerCreatedRoom = false;
  String? directRoomId;
  final knownRooms = <String, Room>{};
  final calls = <String>[];
  final directChatsMap = <String, List<String>>{};
  final ignored = <String>[];
  final accountDataWrites = <({String type, Map<String, Object?> content})>[];
  Map<String, Object?>? createdWith;
  void Function(Map<String, Object?> creation)? onCreateRoom;
  Object? joinedRoomsError;
  Object? leaveError;
  final roomStateErrors = <String, Object>{};
  Duration roomStateDelay = Duration.zero;
  final serverRooms = <String, Map<String, Object?>>{};
  final leftRooms = <String>[];

  @override
  Future<List<String>> getJoinedRooms() async {
    final error = joinedRoomsError;
    if (error != null) throw error;
    return {
      ...roomStateErrors.keys,
      ...serverRooms.keys,
      ...knownRooms.keys,
    }.toList();
  }

  @override
  Future<Map<String, Object?>> getRoomStateWithKey(
    String roomId,
    String eventType,
    String stateKey, {
    Format? format,
  }) async {
    if (roomStateDelay > Duration.zero) await Future.delayed(roomStateDelay);
    final error = roomStateErrors[roomId];
    if (error != null) throw error;
    return serverRooms[roomId]!;
  }

  @override
  String? get userID => '@me:server';

  @override
  Map<String, List<String>> get directChats => directChatsMap;

  @override
  List<String> get ignoredUsers => ignored;

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> content,
  ) async {
    calls.add('setAccountData');
    accountDataWrites.add((type: type, content: Map.of(content)));
  }

  @override
  Future<CachedProfileInformation> getUserProfile(
    String userId, {
    Duration timeout = const Duration(seconds: 30),
    Duration maxCacheAge = const Duration(days: 1),
  }) async {
    calls.add('getUserProfile');
    final error = profileError;
    if (error != null) throw error;
    return CachedProfileInformation.fromProfile(
      ProfileInformation(),
      outdated: false,
      updated: DateTime.now(),
    );
  }

  @override
  String? getDirectChatFromUserId(String userId) => directRoomId;

  @override
  List<Room> get rooms => knownRooms.values.toList();

  @override
  Room? getRoomById(String id) => knownRooms[id];

  @override
  Future<String> createRoom({
    List<Invite3pid>? invite3pid,
    List<String>? invite,
    bool? isDirect,
    CreateRoomPreset? preset,
    List<StateEvent>? initialState,
    String? name,
    String? topic,
    String? roomAliasName,
    Map<String, Object?>? powerLevelContentOverride,
    Visibility? visibility,
    String? roomVersion,
    Map<String, Object?>? creationContent,
  }) async {
    calls.add('createRoom');
    createdWith = {
      'invite': invite,
      'isDirect': isDirect,
      'preset': preset,
      'initialState': initialState,
    };
    onCreateRoom?.call(creationContent ?? const {});
    final error = createError;
    if (error != null) throw error;
    if (registerCreatedRoom) {
      knownRooms['!new:server'] = _FakeRoom(id: '!new:server');
    }
    return '!new:server';
  }

  @override
  Future<SyncUpdate> waitForRoomInSync(
    String roomId, {
    bool join = false,
    bool invite = false,
    bool leave = false,
  }) async {
    calls.add('waitForRoomInSync');
    // Only the sync that follows createRoom fails; accepting an invite must not.
    final error = calls.contains('createRoom') ? syncError : null;
    if (error != null) throw error;
    return SyncUpdate(nextBatch: '');
  }

  Object? inviteError;
  Object? rawProfileError;
  final requested = <String>[];

  @override
  Future<Map<String, Object?>> request(
    RequestType type,
    String action, {
    dynamic data = '',
    String contentType = 'application/json',
    Map<String, Object?>? query,
  }) async {
    requested.add('${type.name} $action');
    final error = rawProfileError;
    if (error != null) throw error;
    return {'displayname': 'Alice'};
  }

  @override
  Future<void> inviteUser(
    String roomId,
    String userId, {
    String? reason,
  }) async {
    calls.add('inviteUser $roomId $userId');
    final error = inviteError;
    if (error != null) throw error;
  }

  @override
  Future<void> leaveRoom(String roomId, {String? reason}) async {
    calls.add('leaveRoom');
    final error = leaveError;
    if (error != null) throw error;
    leftRooms.add(roomId);
  }

  @override
  Future<void> forgetRoom(String roomId) async => calls.add('forgetRoom');
}

void main() {
  const contact = '@alice:server';
  late _FakeClient client;
  late DirectChatDatasourceImpl datasource;

  setUp(() {
    client = _FakeClient();
    datasource = DirectChatDatasourceImpl(client);
  });

  Future<String> create() => datasource.createDirectChat(contactMxId: contact);

  test('a forbidden profile stops the creation', () async {
    client.profileError = MatrixException.fromJson({
      'errcode': 'M_FORBIDDEN',
      'error': 'no',
    });

    await expectLater(
      create(),
      throwsA(isA<CreateDirectChatForbiddenException>()),
    );
    expect(client.calls, ['getUserProfile']);
  });

  test('another profile failure does not stop the creation', () async {
    client.profileError = MatrixException.fromJson({
      'errcode': 'M_NOT_FOUND',
      'error': 'no profile',
    });
    client.syncError = Exception('stop here');

    await expectLater(
      create(),
      throwsA(isA<CreateDirectChatFailedException>()),
    );
    expect(client.calls, contains('createRoom'));
  });

  test('leaves and forgets the room it created when it fails', () async {
    client.syncError = Exception('sync timeout');

    await expectLater(
      create(),
      throwsA(isA<CreateDirectChatFailedException>()),
    );
    expect(client.calls, [
      'getUserProfile',
      'createRoom',
      'waitForRoomInSync',
      'leaveRoom',
      'forgetRoom',
    ]);
  });

  test(
    'a profile lookup that is not a Matrix error is a typed failure',
    () async {
      client.profileError = const SocketException('Network is unreachable');

      await expectLater(
        create(),
        throwsA(isA<CreateDirectChatFailedException>()),
      );
      expect(client.calls, ['getUserProfile']);
    },
  );

  test('an Error after the room is created still cleans it up', () async {
    client.syncError = StateError('sdk bug');

    await expectLater(create(), throwsStateError);
    expect(client.calls, containsAllInOrder(['leaveRoom', 'forgetRoom']));
  });

  test('an Error while cleaning up does not replace the first one', () async {
    client.syncError = StateError('sdk bug');
    client.leaveError = TypeError();

    await expectLater(create(), throwsStateError);
    expect(client.calls, contains('leaveRoom'));
  });

  test('an Error before the room exists is not wrapped', () async {
    client.createError = StateError('sdk bug');

    await expectLater(create(), throwsStateError);
    expect(client.calls, isNot(contains('leaveRoom')));
  });

  group('when the server creates the room but answers with an error', () {
    final unreachable = MatrixException.fromJson({
      'errcode': 'M_UNKNOWN',
      'error': "Can't connect to server nowhere.test",
    });

    setUp(() => client.createError = unreachable);

    Future<void> expectFails() => expectLater(
      create(),
      throwsA(
        isA<CreateDirectChatFailedException>().having(
          (e) => e.cause,
          'cause',
          unreachable,
        ),
      ),
    );

    void addSynced(String id, Map<String, Object?> creation) =>
        client.knownRooms[id] = _FakeRoom(id: id, creation: creation);

    test('leaves the room that was already synced', () async {
      client.onCreateRoom = (creation) => addSynced('!leftover', creation);

      await expectFails();

      expect(client.leftRooms, ['!leftover']);
      expect(client.calls.last, 'forgetRoom');
    });

    test('leaves the room that was not synced yet', () async {
      client.onCreateRoom = (creation) =>
          client.serverRooms['!leftover'] = creation;

      await expectFails();

      expect(client.leftRooms, ['!leftover']);
    });

    test('keeps the rooms that arrive at the same moment', () async {
      client.onCreateRoom = (creation) {
        addSynced('!plain', {});
        addSynced('!synced', {
          for (final key in creation.keys) key: 'another attempt',
        });
        client.serverRooms['!unsynced'] = {
          for (final key in creation.keys) key: 'another device',
        };
        client.serverRooms['!leftover'] = creation;
      };

      await expectFails();

      expect(client.leftRooms, ['!leftover']);
    });

    test('leaves nothing when no room was created', () async {
      addSynced('!plain', {});
      client.serverRooms['!unsynced'] = {};

      await expectFails();

      expect(client.leftRooms, isEmpty);
    });

    test('each attempt leaves only its own room', () async {
      final ids = ['!first', '!second'].iterator;
      client.onCreateRoom = (creation) {
        ids.moveNext();
        addSynced(ids.current, creation);
      };

      await expectFails();
      expect(client.leftRooms, ['!first']);
      await expectFails();

      expect(client.leftRooms, ['!first', '!second']);
    });

    test('leaves the synced room whose creation is not known yet', () async {
      client.onCreateRoom = (creation) {
        client.knownRooms['!leftover'] = _FakeRoom(
          id: '!leftover',
          creation: null,
        );
        client.serverRooms['!leftover'] = creation;
      };

      await expectFails();

      expect(client.leftRooms, ['!leftover']);
    });

    for (final error in [Exception('forbidden'), TypeError()]) {
      test('keeps looking after a room it cannot read: $error', () async {
        client.roomStateErrors['!unreadable'] = error;
        client.onCreateRoom = (creation) =>
            client.serverRooms['!leftover'] = creation;

        await expectFails();

        expect(client.leftRooms, ['!leftover']);
      });
    }

    test('a slow unsynced room does not hide the synced one', () {
      fakeAsync((async) {
        client.roomStateDelay = const Duration(seconds: 35);
        client.serverRooms['!slow'] = {};
        client.onCreateRoom = (creation) => addSynced('!leftover', creation);
        create().then<void>((_) {}, onError: (_) {});

        async.elapse(const Duration(seconds: 15));

        expect(client.leftRooms, ['!leftover']);
      });
    });

    test('leaves the synced room when the rooms cannot be listed', () async {
      client.joinedRoomsError = const SocketException('offline');
      client.onCreateRoom = (creation) => addSynced('!leftover', creation);

      await expectFails();

      expect(client.leftRooms, ['!leftover']);
    });

    test('gives up a slow lookup and leaves nothing afterwards', () {
      fakeAsync((async) {
        client.roomStateDelay = const Duration(seconds: 35);
        client.roomStateErrors['!slow1'] = Exception('timeout');
        client.roomStateErrors['!slow2'] = Exception('timeout');
        client.onCreateRoom = (creation) =>
            client.serverRooms['!leftover'] = creation;
        Object? failure;
        create().then<void>((_) {}, onError: (Object e) => failure = e);

        async.elapse(const Duration(seconds: 15));

        expect(
          failure,
          isA<CreateDirectChatFailedException>().having(
            (e) => e.cause,
            'cause',
            unreachable,
          ),
        );
        async.elapse(const Duration(minutes: 5));
        expect(client.leftRooms, isEmpty);
      });
    });

    test('keeps the first error when the room list is malformed', () async {
      client.joinedRoomsError = TypeError();

      await expectFails();

      expect(client.leftRooms, isEmpty);
    });

    test('keeps the first error when leaving throws an Error', () async {
      client.onCreateRoom = (creation) => addSynced('!leftover', creation);
      client.leaveError = TypeError();

      await expectFails();

      expect(client.calls, contains('leaveRoom'));
    });

    test('keeps the first error when the rooms cannot be listed', () async {
      client.joinedRoomsError = const SocketException('offline');

      await expectFails();

      expect(client.leftRooms, isEmpty);
    });
  });

  test(
    'creates an invited, direct, private room and records it as a DM',
    () async {
      client.registerCreatedRoom = true;

      expect(await create(), '!new:server');

      expect(client.createdWith, {
        'invite': [contact],
        'isDirect': true,
        'preset': CreateRoomPreset.trustedPrivateChat,
        'initialState': null,
      });
      expect(client.accountDataWrites, hasLength(1));
      expect(client.accountDataWrites.single.type, 'm.direct');
      expect(client.accountDataWrites.single.content, {
        contact: ['!new:server'],
      });
      expect(client.calls, isNot(contains('leaveRoom')));
    },
  );

  group('with an existing direct chat', () {
    const existingId = '!dm:server';

    void givenExisting(_FakeRoom room) {
      client.directRoomId = existingId;
      client.knownRooms[existingId] = room;
    }

    // The new room is not registered in the fake client, so the creation stops
    // after createRoom; reaching it proves the existing chat was not reused.
    Future<void> expectCreatesANewRoom() async {
      client.syncError = Exception('stop after createRoom');
      await expectLater(
        create(),
        throwsA(isA<CreateDirectChatFailedException>()),
      );
      expect(client.calls, contains('createRoom'));
    }

    test('a joined chat is returned without creating a room', () async {
      givenExisting(_FakeRoom(id: existingId));

      expect(await create(), existingId);
      expect(client.calls, ['getUserProfile']);
    });

    test('a pending invite is accepted', () async {
      final room = _FakeRoom(id: existingId, membership: Membership.invite);
      givenExisting(room);

      expect(await create(), existingId);
      expect(room.joinCalled, isTrue);
      expect(client.calls, isNot(contains('createRoom')));
    });

    test('an invite that does not become joined creates a new room', () async {
      givenExisting(
        _FakeRoom(
          id: existingId,
          membership: Membership.invite,
          joinedAfterJoin: false,
        ),
      );

      await expectCreatesANewRoom();
    });

    test('an abandoned chat creates a new room', () async {
      givenExisting(_FakeRoom(id: existingId, abandoned: true));

      await expectCreatesANewRoom();
    });

    test('a mapping to another person creates a new room', () async {
      givenExisting(_FakeRoom(id: existingId, peer: '@bob:server'));

      await expectCreatesANewRoom();
    });

    test('a left chat creates a new room', () async {
      givenExisting(_FakeRoom(id: existingId, membership: Membership.leave));

      await expectCreatesANewRoom();
    });
  });

  group('isUsableDirectChat', () {
    test('is false for an unknown room', () {
      expect(
        datasource.isUsableDirectChat(
          roomId: '!x:server',
          contactMxId: contact,
        ),
        isFalse,
      );
    });

    test('is true for a DM with the contact and false for another', () {
      client.knownRooms['!dm:server'] = _FakeRoom(id: '!dm:server');

      expect(
        datasource.isUsableDirectChat(
          roomId: '!dm:server',
          contactMxId: contact,
        ),
        isTrue,
      );
      expect(
        datasource.isUsableDirectChat(
          roomId: '!dm:server',
          contactMxId: '@bob:server',
        ),
        isFalse,
      );
    });
  });

  group('findDirectChat', () {
    String? find() => datasource.findDirectChat(contactMxId: contact);

    test('is null without a direct mapping', () {
      expect(find(), isNull);
    });

    test('returns the mapped room', () {
      client.directRoomId = '!dm:server';
      client.knownRooms['!dm:server'] = _FakeRoom(id: '!dm:server');

      expect(find(), '!dm:server');
    });

    test('is null when the mapped room is not loaded', () {
      client.directRoomId = '!dm:server';

      expect(find(), isNull);
    });

    test('is null for an abandoned room', () {
      client.directRoomId = '!dm:server';
      client.knownRooms['!dm:server'] = _FakeRoom(
        id: '!dm:server',
        abandoned: true,
      );

      expect(find(), isNull);
    });

    test('is null when the mapped room became a group', () {
      client.directRoomId = '!dm:server';
      client.knownRooms['!dm:server'] = _FakeRoom(
        id: '!dm:server',
        joinedCount: 3,
      );

      expect(find(), isNull);
    });

    test('is null when the mapped room is a DM with another person', () {
      client.directRoomId = '!dm:server';
      client.knownRooms['!dm:server'] = _FakeRoom(
        id: '!dm:server',
        peer: '@bob:server',
      );

      expect(find(), isNull);
    });
  });

  group('a direct chat the person left', () {
    void knowRooms(Map<String, _FakeRoom> rooms) {
      client.knownRooms.addAll(rooms);
      client.directChatsMap[contact] = rooms.keys.toList();
    }

    test('findDirectChat_whenTheSdkPicksTheLeftOne_returnsTheLiveOne', () {
      client.directRoomId = '!gone:server';
      knowRooms({
        '!gone:server': _FakeRoom(id: '!gone:server', abandoned: true),
        '!live:server': _FakeRoom(id: '!live:server'),
      });

      expect(datasource.findDirectChat(contactMxId: contact), '!live:server');
    });

    test('findGoneDirectChat_returnsTheJoinedLeftChat', () {
      knowRooms({
        '!gone:server': _FakeRoom(id: '!gone:server', abandoned: true),
      });

      expect(
        datasource.findGoneDirectChat(contactMxId: contact),
        '!gone:server',
      );
    });

    test('isIgnoredUser_readsTheIgnoreList', () {
      client.ignored.add(contact);

      expect(datasource.isIgnoredUser(contactMxId: contact), isTrue);
      expect(datasource.isIgnoredUser(contactMxId: '@bob:server'), isFalse);
    });

    test('inviteBack_whenTheServerRefuses_isFalse', () async {
      client.inviteError = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'refused',
      });

      expect(
        await datasource.inviteBack(
          roomId: '!gone:server',
          contactMxId: contact,
        ),
        isFalse,
      );
    });

    test('inviteBack_whenTheServerCannotBeReached_throws', () async {
      client.inviteError = Exception('offline');

      expect(
        datasource.inviteBack(roomId: '!gone:server', contactMxId: contact),
        throwsA(isA<InviteBackFailedException>()),
      );
    });

    test('inviteBack_whenTheServerAccepts_isTrue', () async {
      expect(
        await datasource.inviteBack(
          roomId: '!gone:server',
          contactMxId: contact,
        ),
        isTrue,
      );
      expect(client.calls, ['inviteUser !gone:server $contact']);
    });

    MatrixException answered(int status, String errcode) => MatrixException(
      http.Response(jsonEncode({'errcode': errcode, 'error': 'x'}), status),
    );

    test('isUnknownUser_onlyA404ProfileIsProof', () async {
      // What Synapse answers for a deactivated, erased account.
      client.rawProfileError = answered(404, 'M_UNKNOWN');
      expect(await datasource.isUnknownUser(contactMxId: contact), isTrue);

      client.rawProfileError = answered(403, 'M_FORBIDDEN');
      expect(await datasource.isUnknownUser(contactMxId: contact), isFalse);

      client.rawProfileError = answered(502, 'M_UNKNOWN');
      expect(await datasource.isUnknownUser(contactMxId: contact), isFalse);

      client.rawProfileError = const SocketException('offline');
      expect(await datasource.isUnknownUser(contactMxId: contact), isFalse);

      client.rawProfileError = null;
      expect(await datasource.isUnknownUser(contactMxId: contact), isFalse);
    });

    test('isUnknownUser_asksTheServerNotTheCache', () async {
      await datasource.isUnknownUser(contactMxId: contact);

      expect(client.requested, [
        'GET /client/v3/profile/${Uri.encodeComponent(contact)}',
      ]);
      expect(client.calls, isNot(contains('getUserProfile')));
    });

    test('goneDirectChats_listsThePersonAndTheLeftChat', () {
      knowRooms({
        '!gone:server': _FakeRoom(id: '!gone:server', abandoned: true),
      });

      final gone = datasource.goneDirectChats();
      expect(gone.peerIds, {contact});
      expect(gone.roomIds, {'!gone:server'});
    });

    test('goneDirectChats_whenALiveChatAlsoExists_keepsThePerson', () {
      knowRooms({
        '!gone:server': _FakeRoom(id: '!gone:server', abandoned: true),
        '!live:server': _FakeRoom(id: '!live:server'),
      });

      final gone = datasource.goneDirectChats();
      expect(gone.peerIds, isEmpty);
      expect(gone.roomIds, {'!gone:server'});
    });

    test('goneDirectChats_whenTheOtherChatBecameAGroup_hidesThePerson', () {
      knowRooms({
        '!gone:server': _FakeRoom(id: '!gone:server', abandoned: true),
        '!group:server': _FakeRoom(id: '!group:server', joinedCount: 3),
      });

      expect(datasource.goneDirectChats().peerIds, {contact});
    });

    test('goneDirectChats_whenTheMemberIsNotLoaded_keepsThePerson', () {
      // The SDK does not call a chat abandoned until the member is loaded.
      knowRooms({'!dm:server': _FakeRoom(id: '!dm:server')});

      expect(datasource.goneDirectChats().peerIds, isEmpty);
    });

    test('goneDirectChats_withoutAnActiveClient_isEmpty', () {
      expect(
        const DirectChatDatasourceImpl(null).goneDirectChats().peerIds,
        isEmpty,
      );
    });
  });

  test('without an active client it is a programmer error', () {
    expect(
      () => const DirectChatDatasourceImpl(
        null,
      ).createDirectChat(contactMxId: contact),
      throwsStateError,
    );
  });
}
