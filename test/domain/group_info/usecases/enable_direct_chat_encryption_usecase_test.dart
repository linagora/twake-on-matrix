import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_direct_chat_encryption_usecase.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_group_encryption_usecase.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';

import '../../scheduled_message/usecases/fake_scheduled_message_source.dart';

const _roomId = '!dm:hs.test';

final _message = ScheduledMessage(
  id: 'a',
  roomId: _roomId,
  text: 'later',
  sendAt: DateTime.utc(2027),
  content: const {'msgtype': 'm.text', 'body': 'later'},
);

class _Rooms extends Fake implements GroupInfoRepository {
  bool encrypted = false;
  Exception? failure;
  void Function()? onWrite;
  final writes = <String>[];

  @override
  bool isEncrypted(String roomId) => encrypted;

  @override
  Future<void> enableEncryption(String roomId) async {
    writes.add(roomId);
    onWrite?.call();
    if (failure case final failure?) throw failure;
  }
}

void main() {
  late _Rooms rooms;
  late FakeScheduledMessageSource scheduled;

  setUp(() {
    rooms = _Rooms();
    scheduled = FakeScheduledMessageSource();
  });

  Future<void> enable() => EnableDirectChatEncryptionUseCase(
    enableEncryption: EnableGroupEncryptionUseCase(rooms),
    repository: rooms,
    scheduledMessages: scheduled,
  ).execute(_roomId);

  test('encrypts the room once', () async {
    await enable();

    expect(rooms.writes, [_roomId]);
    expect(scheduled.calls, ['list $_roomId']);
  });

  test('an encrypted room is a success without any request', () async {
    rooms.encrypted = true;
    scheduled.messages = [_message];

    await enable();

    expect(rooms.writes, isEmpty);
    expect(scheduled.supportChecks, 0);
  });

  test('a scheduled message blocks it', () async {
    scheduled.messages = [_message];

    await expectLater(
      enable(),
      throwsA(isA<PendingScheduledMessagesException>()),
    );
    expect(rooms.writes, isEmpty);
  });

  test('a server without scheduled messages does not block it', () async {
    scheduled.supported = false;

    await enable();

    expect(rooms.writes, [_roomId]);
    expect(scheduled.calls, isEmpty);
  });

  for (final (reason, prepare) in <(String, void Function())>[
    (
      'the support check fails',
      () => scheduled.supportError = const ScheduledMessageRequestFailed(),
    ),
    (
      'the list cannot be read',
      () => scheduled.listError = const ScheduledMessageRequestFailed(),
    ),
  ]) {
    test('writes nothing when $reason', () async {
      prepare();

      await expectLater(
        enable(),
        throwsA(isA<EnableGroupEncryptionException>()),
      );
      expect(rooms.writes, isEmpty);
    });
  }

  for (final (name, messages) in [
    ('no message', <ScheduledMessage>[]),
    ('a message', [_message]),
  ]) {
    test('someone else encrypting during the check is a success '
        'with $name scheduled', () async {
      final gate = scheduled.listGate = Completer<void>();
      scheduled.messages = messages;
      final enabling = enable();
      await pumpEventQueue();

      rooms.encrypted = true;
      gate.complete();

      await enabling;
      expect(rooms.writes, isEmpty);
    });
  }

  test('a refused write fails', () async {
    rooms.failure = Exception('refused');

    await expectLater(enable(), throwsA(isA<EnableGroupEncryptionException>()));
  });

  test('a write that fails once the room is encrypted is a success', () async {
    rooms
      ..failure = Exception('timeout')
      ..onWrite = () => rooms.encrypted = true;

    await enable();

    expect(rooms.writes, [_roomId]);
  });
}
