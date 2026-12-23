import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/forget_archived_room_usecase.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/rejoin_archived_room_usecase.dart';

import '../../fixtures/fake_archived_rooms_source.dart';

final failed = ArchivedRoomActionFailedException(cause: Exception('failed'));
Future<void> rejoin(FakeArchivedRoomsSource source) =>
    RejoinArchivedRoomUseCase(source).execute('!a');

Future<void> forget(FakeArchivedRoomsSource source) =>
    ForgetArchivedRoomUseCase(source).execute('!a');

const rejoined = ['join !a', 'removeRecord !a', 'waitForJoin !a'];
const forgotten = ['forget !a', 'dropForgotten !a'];

final _cases = [
  (
    'rejoin joins the same room, drops its record and waits for it',
    (FakeArchivedRoomsSource _) {},
    rejoin,
    completes,
    rejoined,
  ),
  (
    'a rejoin the sync does not bring in time is reported',
    (FakeArchivedRoomsSource source) =>
        source.waitError = const ArchivedRoomNotSyncedException(),
    rejoin,
    throwsA(isA<ArchivedRoomNotSyncedException>()),
    rejoined,
  ),
  (
    'a refused rejoin keeps the record',
    (FakeArchivedRoomsSource source) =>
        source.joinError = const ArchivedRoomInvitationRequiredException(),
    rejoin,
    throwsA(isA<ArchivedRoomInvitationRequiredException>()),
    ['join !a'],
  ),
  (
    'a rejoin stays a success when the record cannot be removed',
    (FakeArchivedRoomsSource source) => source.removeError = failed,
    rejoin,
    completes,
    rejoined,
  ),
  (
    'forget drops the record after the server forgot the room',
    (FakeArchivedRoomsSource _) {},
    forget,
    completes,
    forgotten,
  ),
  (
    'a record that cannot be dropped after the server forgot the room is reported',
    (FakeArchivedRoomsSource source) => source.removeError = failed,
    forget,
    throwsA(isA<ArchivedRoomActionFailedException>()),
    forgotten,
  ),
  (
    'a failed forget keeps the record',
    (FakeArchivedRoomsSource source) => source.forgetError = failed,
    forget,
    throwsA(isA<ArchivedRoomActionFailedException>()),
    ['forget !a'],
  ),
];

void main() {
  for (final (name, arrange, action, outcome, calls) in _cases) {
    test(name, () async {
      final source = FakeArchivedRoomsSource();
      arrange(source);

      await expectLater(action(source), outcome);

      expect(source.calls, calls);
    });
  }

  for (final (name, waitError, outcome) in [
    ('ends when the sync brings the room', null, completes),
    (
      'says the room is not synced yet',
      const ArchivedRoomNotSyncedException(),
      throwsA(isA<ArchivedRoomNotSyncedException>()),
    ),
  ]) {
    test('a rejoin $name while its record is still being removed', () async {
      final source = FakeArchivedRoomsSource()
        ..waitError = waitError
        ..removeGate = Completer();

      await expectLater(
        rejoin(source).timeout(const Duration(seconds: 1)),
        outcome,
      );

      expect(source.calls, rejoined);
      source.removeGate!.complete();
    });
  }
}
