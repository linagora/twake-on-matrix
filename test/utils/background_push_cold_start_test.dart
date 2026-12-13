import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/utils/background_push.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../domain/usecase/room/send_text_message_interactor_test.mocks.dart';
import '../fake_client.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.clientOrNull);

  @override
  final Client? clientOrNull;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

/// Guards behaviour that `main` already has (`goToRoom` waits for
/// `roomsLoading`): this PR no longer waits for the rooms before the first
/// frame, so the tap can now reach the app while `client.roomsLoading` is
/// still pending, and that wait must stay. The test is green before and
/// after the PR; it is not a red-first test of this change.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const roomId = '!room:example.com';

  late MockClient client;
  late MockRoom room;
  late Completer<void> roomsLoaded;
  late BackgroundPush push;

  setUp(() async {
    client = MockClient();
    room = MockRoom();
    roomsLoaded = Completer<void>();
    when(room.id).thenReturn(roomId);
    when(room.client).thenReturn(client);
    when(client.roomsLoading).thenAnswer((_) => roomsLoaded.future);
    when(client.accountDataLoading).thenReturn(null);
    // The room is in the client once its rooms are loaded.
    when(
      client.getRoomById(roomId),
    ).thenAnswer((_) => roomsLoaded.isCompleted ? room : null);
    push = BackgroundPush(_FakeMatrixState(client), await getClient());
    TwakeApp.router.go('/');
  });

  String location() =>
      TwakeApp.router.routeInformationProvider.value.uri.toString();

  test(
    'guard: a tap on a notification while the rooms are loading does not take '
    'the room for an unknown one',
    () async {
      final opening = push.goToRoom(roomId);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      verifyNever(client.waitForRoomInSync(any));
      expect(location(), '/');

      roomsLoaded.complete();
      await opening;

      verifyNever(client.waitForRoomInSync(any));
      expect(location(), const RoomRoute(roomid: roomId).location);
    },
  );
}
