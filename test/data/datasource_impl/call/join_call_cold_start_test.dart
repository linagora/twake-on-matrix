import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource/call/call_media_datasource.dart';
import 'package:twake_chat/data/datasource/call/call_token_datasource.dart';
import 'package:twake_chat/data/datasource_impl/call/matrix_rtc_datasource_impl.dart';
import 'package:twake_chat/data/model/call/sfu_token_request.dart';
import 'package:twake_chat/data/repository/call/call_repository_impl.dart';
import 'package:twake_chat/domain/call/usecases/join_call_usecase.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';

// A call ring answered from the notification while the app was closed: the
// app opens before the rooms are read from the database, so the room of the
// call is not "absent" yet, it is not loaded yet. Joining waits for the
// rooms; a room that is still absent once they are loaded is really not
// there. The whole join path is exercised (use case, repository, datasource).

const _roomId = '!room:hs.test';

class _Room extends Fake implements Room {
  @override
  String get id => _roomId;

  @override
  bool get encrypted => false;

  @override
  bool get isDirectChat => true;

  @override
  Membership get membership => Membership.join;

  @override
  String? get roomVersion => '10';

  @override
  bool canChangeStateEvent(String action) => true;

  @override
  Future<Room> postLoad() async => this;

  @override
  Event? getState(String type, [String stateKey = '']) => null;
}

class _Client extends Fake implements Client {
  _Client({required this.hasRoom});

  /// The room is in the client once the rooms are loaded, if the account has
  /// it at all.
  final bool hasRoom;
  final loaded = Completer<void>();

  @override
  Future<void>? get roomsLoading => loaded.future;

  Completer<void>? accountDataGate;

  @override
  Future<void>? get accountDataLoading => accountDataGate?.future;

  @override
  Room? getRoomById(String id) =>
      hasRoom && loaded.isCompleted ? _Room() : null;

  @override
  String? get userID => '@bob:hs.test';

  @override
  String? get deviceID => 'BOB';

  @override
  Future<OpenIdCredentials> requestOpenIdToken(
    String userId,
    Map<String, Object?> body,
  ) async => OpenIdCredentials(
    accessToken: 'openid',
    expiresIn: 3600,
    matrixServerName: 'hs.test',
    tokenType: 'Bearer',
  );
}

class _Token implements CallTokenDatasource {
  @override
  Future<CallServer> fetchServer(
    String serviceUrl,
    SfuTokenRequest request,
  ) async => const CallServer(url: 'wss://lk.test', token: 'jwt');
}

/// Reaching the media means every lookup of the room before it succeeded.
class _Media extends Fake implements CallMediaDatasource {
  @override
  Future<void> connect(CallServer server, CallMediaState media) async =>
      throw const CallConnectionFailedException();

  @override
  Future<void> disconnect() async {}
}

void main() {
  Future<void> join(_Client client) => JoinCallUseCase(
    CallRepositoryImpl(
      rtcDatasource: MatrixRtcDatasourceImpl(client),
      tokenDatasource: _Token(),
      mediaDatasource: _Media(),
    ),
  ).execute(roomId: _roomId, serviceUrl: 'https://rtc.test', isVideo: true);

  test('answering a ring while the rooms are loading waits for them instead '
      'of failing on an unknown room', () async {
    final client = _Client(hasRoom: true);
    Object? outcome;
    final joining = join(
      client,
    ).then<void>((_) {}, onError: (Object error) => outcome = error);
    await pumpEventQueue();

    expect(outcome, isNull, reason: 'the join must still be waiting');

    client.loaded.complete();
    await joining;

    // The room was found; the join went on up to the media.
    expect(outcome, isA<CallConnectionFailedException>());
  });

  test('answering a ring waits for the account data too, so a direct room '
      'is known as direct', () async {
    final client = _Client(hasRoom: true)
      ..loaded.complete()
      ..accountDataGate = Completer<void>();
    Object? outcome;
    final joining = join(
      client,
    ).then<void>((_) {}, onError: (Object error) => outcome = error);
    await pumpEventQueue();

    expect(outcome, isNull, reason: 'the join must still be waiting');

    client.accountDataGate!.complete();
    await joining;

    expect(outcome, isA<CallConnectionFailedException>());
  });

  test('the account data that cannot be read fails the join before the '
      'media, as not loaded yet', () async {
    final client = _Client(hasRoom: true)
      ..loaded.complete()
      ..accountDataGate = Completer<void>();
    final joining = join(client);
    client.accountDataGate!.completeError(Exception('database'));

    await expectLater(
      joining,
      throwsA(isA<CallAccountDataNotLoadedException>()),
    );
  });

  test('a room really absent once the rooms are loaded still fails as '
      'room not found', () async {
    final client = _Client(hasRoom: false)..loaded.complete();

    await expectLater(join(client), throwsA(isA<CallRoomNotFoundException>()));
  });

  test('a room absent after the rooms finished loading fails as room not '
      'found, after waiting for them', () async {
    final client = _Client(hasRoom: false);
    Object? outcome;
    final joining = join(
      client,
    ).then<void>((_) {}, onError: (Object error) => outcome = error);
    await pumpEventQueue();
    expect(outcome, isNull, reason: 'the join must still be waiting');

    client.loaded.complete();
    await joining;

    expect(outcome, isA<CallRoomNotFoundException>());
  });
}
