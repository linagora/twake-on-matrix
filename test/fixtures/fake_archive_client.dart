import 'dart:async';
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
  Object? forgetError;
  Future<void> _transactions = Future.value();

  @override
  Future<void> transaction(Future<void> Function() action) {
    final run = _transactions.then((_) => action());
    _transactions = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<void> forgetRoom(String roomId) async {
    if (forgetError != null) throw forgetError!;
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
  final List<Object> nextWriteErrors = [];
  int writeAttempts = 0;
  Future<void>? writeGate;
  Future<void>? requestGate;
  Object? joinError;
  Object? forgetError;
  Object? archiveError;
  Future<void>? loading = Future.value();
  Future<void> roomSync = Future.value();
  Object? roomSyncError;
  Future<void> archiveLoad = Future.value();
  final List<String> calls = [];
  final List<ArchivedRoom> archived = [];

  @override
  String? prevBatch = 'since';

  @override
  PresenceType? syncPresence = PresenceType.unavailable;

  RoomsUpdate serverRooms = RoomsUpdate();
  Object? syncError;
  Future<void>? syncGate;
  final List<Filter> syncFilters = [];
  final List<PresenceType?> syncPresences = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => invocation.memberName == #sync
      ? _answerSync(invocation.namedArguments)
      : super.noSuchMethod(invocation);

  Future<SyncUpdate> _answerSync(Map<Symbol, Object?> request) async {
    syncFilters.add(
      Filter.fromJson(
        jsonDecode(request[#filter]! as String) as Map<String, Object?>,
      ),
    );
    syncPresences.add(request[#setPresence] as PresenceType?);
    await syncGate;
    if (syncError != null) throw syncError!;
    return SyncUpdate(nextBatch: 'n', rooms: serverRooms);
  }

  @override
  CachedStreamController<SyncUpdate> onSync = CachedStreamController();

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
    await requestGate;
    if (readError != null) throw readError!;
    final content = serverContent;
    if (content == null) throw matrixError('M_NOT_FOUND');
    return content;
  }

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> body,
  ) async {
    await writeGate;
    writeAttempts++;
    if (nextWriteErrors.isNotEmpty) throw nextWriteErrors.removeAt(0);
    if (writeError != null) throw writeError!;
    serverContent = body;
  }

  @override
  Future<List<ArchivedRoom>> loadArchiveWithTimeline() async {
    await _answer('loadArchive', archiveLoad, archiveError);
    return archived;
  }

  @override
  Future<String> joinRoomById(
    String roomId, {
    String? reason,
    ThirdPartySigned? thirdPartySigned,
    List<String>? via,
  }) async {
    await _answer('join $roomId', requestGate, joinError);
    return roomId;
  }

  @override
  Future<SyncUpdate> waitForRoomInSync(
    String roomId, {
    bool join = false,
    bool invite = false,
    bool leave = false,
  }) async {
    await _answer('wait $roomId', roomSync, roomSyncError);
    return SyncUpdate(nextBatch: '');
  }

  @override
  Future<void> forgetRoom(String roomId) =>
      _answer('forget $roomId', requestGate, forgetError);

  Future<void> _answer(String call, Future<void>? gate, Object? error) async {
    calls.add(call);
    await gate;
    if (error != null) throw error;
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
  MatrixEvent? ownMember;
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
  StrippedStateEvent? getState(String typeKey, [String stateKey = '']) =>
      typeKey == EventTypes.RoomMember && stateKey == myUserId
      ? ownMember
      : null;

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
}) => MatrixEvent(
  type: EventTypes.RoomMember,
  eventId: '\$$membership$at',
  senderId: sender,
  stateKey: myUserId,
  originServerTs: DateTime.fromMillisecondsSinceEpoch(at),
  content: {'membership': membership, 'reason': ?reason},
);

class ObservedSync extends CachedStreamController<SyncUpdate> {
  final StreamController<SyncUpdate> _updates = StreamController.broadcast();

  bool get hasListener => _updates.hasListener;

  @override
  Stream<SyncUpdate> get stream => _updates.stream;

  @override
  void add(SyncUpdate value) => _updates.add(value);
}

MatrixEvent departure(
  String membership, {
  required String from,
  int at = 1000,
}) => memberEvent(membership, at: at)
  ..unsigned = {
    'prev_content': {'membership': from},
  };
