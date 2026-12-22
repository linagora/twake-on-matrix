import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';

const myUserId = '@me:example.org';

MatrixException matrixError(String code) =>
    MatrixException.fromJson({'errcode': code, 'error': code});

class FakeDatabase extends Fake implements DatabaseApi {
  final List<String> forgotten = [];
  Future<void>? gate;
  Future<void> _transactions = Future.value();

  @override
  Future<void> transaction(Future<void> Function() action) {
    final run = _transactions.then((_) => action());
    _transactions = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<void> forgetRoom(String roomId) async {
    forgotten.add(roomId);
    await gate;
  }
}

class FakeArchiveClient extends Fake implements Client {
  @override
  String? userID = myUserId;

  @override
  bool get formatLocalpart => true;

  @override
  bool get mxidLocalPartFallback => true;

  @override
  final List<Room> rooms = [];

  @override
  final FakeDatabase database = FakeDatabase();

  @override
  Map<String, BasicEvent> accountData = {};

  Map<String, Object?>? serverContent;
  Object? readError;
  Object? writeError;
  int writeAttempts = 0;
  Future<void>? writeGate;
  Future<void>? loading = Future.value();
  final List<String> calls = [];

  @override
  String? prevBatch = 'since';

  @override
  PresenceType? syncPresence = PresenceType.unavailable;

  RoomsUpdate serverRooms = RoomsUpdate();
  Object? syncError;
  Future<void>? syncGate;
  final List<RoomFilter?> syncFilters = [];
  final List<PresenceType?> syncPresences = [];

  @override
  Future<SyncUpdate> sync({
    String? filter,
    String? since,
    bool? fullState,
    PresenceType? setPresence,
    int? timeout,
    bool? useStateAfter,
  }) async {
    syncFilters.add(
      Filter.fromJson(jsonDecode(filter!) as Map<String, Object?>).room,
    );
    syncPresences.add(setPresence);
    await syncGate;
    if (syncError != null) throw syncError!;
    return SyncUpdate(nextBatch: 'n', rooms: serverRooms);
  }

  @override
  final CachedStreamController<SyncUpdate> onSync = CachedStreamController();

  @override
  Future<void>? get accountDataLoading => loading;

  @override
  Future<void>? get roomsLoading => loading;

  @override
  Room? getRoomById(String id) {
    for (final room in rooms) {
      if (room.id == id) return room;
    }
    return null;
  }

  @override
  Future<Map<String, Object?>> getAccountData(
    String userId,
    String type,
  ) async {
    if (readError != null) throw readError!;
    final content = serverContent;
    if (content == null) throw matrixError('M_NOT_FOUND');
    return content;
  }

  @override
  Future<void> forgetRoom(String roomId) async => calls.add('forget $roomId');

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> body,
  ) async {
    await writeGate;
    writeAttempts++;
    if (writeError != null) throw writeError!;
    serverContent = body;
  }
}

class FakeArchiveRoom extends Fake implements Room {
  FakeArchiveRoom(
    this.id,
    this.client, {
    this.membership = Membership.join,
    this.isDirectChat = false,
  });

  @override
  final String id;

  @override
  final Client client;

  @override
  Membership membership;

  final String title = 'Team';
  Object? leaveError;
  Object? forgetError;
  Object? nameError;
  final List<String> calls = [];

  @override
  final bool isDirectChat;

  @override
  Uri? get avatar => Uri.parse('mxc://example.org/avatar');

  @override
  String getLocalizedDisplayname([
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  ]) => nameError == null ? title : throw nameError!;

  @override
  User unsafeGetUserFromMemoryOrFallback(String mxID) =>
      User(mxID, room: this, displayName: 'Bob');

  @override
  Future<void> leave() async {
    calls.add('leave');
    if (leaveError != null) throw leaveError!;
    membership = Membership.leave;
  }

  @override
  Future<void> forget() async {
    calls.add('forget');
    if (forgetError != null) throw forgetError!;
  }
}

MatrixEvent memberEvent(
  String membership, {
  String sender = myUserId,
  String? reason,
  int at = 1000,
  String? previous,
}) => MatrixEvent(
  type: EventTypes.RoomMember,
  eventId: '\$$membership$at',
  senderId: sender,
  stateKey: myUserId,
  originServerTs: DateTime.fromMillisecondsSinceEpoch(at),
  content: {'membership': membership, 'reason': ?reason},
  unsigned: previous == null
      ? null
      : {
          'prev_content': {'membership': previous},
        },
);
