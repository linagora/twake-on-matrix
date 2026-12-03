import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/domain/seen_by/entities/message_receipts.dart';
import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';
import 'package:twake_chat/domain/seen_by/policy/message_readers_policy.dart';
import 'package:twake_chat/domain/seen_by/repositories/message_readers_repository.dart';
import 'package:twake_chat/domain/seen_by/usecases/get_message_readers_usecase.dart';

class _FakeMessageReadersRepository implements MessageReadersRepository {
  _FakeMessageReadersRepository(this.receipts);

  final MessageReceipts receipts;
  final askedOrders = <List<String>>[];
  final askedReaders = <(String, List<ReadReceipt>)>[];

  @override
  Future<MessageReceipts> receiptsOf(
    SeenByMessage message, {
    List<String> loadedEventIdsNewestFirst = const [],
  }) async {
    askedOrders.add(loadedEventIdsNewestFirst);
    return receipts;
  }

  @override
  Future<List<MessageReader>> readersOf(
    String roomId,
    List<ReadReceipt> receipts,
  ) async {
    askedReaders.add((roomId, receipts));
    return [
      for (final receipt in receipts)
        MessageReader(
          userId: receipt.userId,
          displayName: receipt.userId,
          readAt: receipt.readAt,
        ),
    ];
  }
}

const _roomId = '!room:example.com';
const _sender = '@sender:example.com';
const _alice = '@alice:example.com';
const _bob = '@bob:example.com';
const _newest = r'$newest';
const _target = r'$target';
const _older = r'$older';
const _message = SeenByMessage(
  roomId: _roomId,
  eventId: _target,
  senderId: _sender,
);

ReadReceipt _receipt(String userId, String eventId) => ReadReceipt(
  userId: userId,
  eventId: eventId,
  readAt: DateTime.utc(2026, 12, 3, 10),
);

_FakeMessageReadersRepository _repositoryWith(List<ReadReceipt> receipts) =>
    _FakeMessageReadersRepository(
      MessageReceipts(
        receiptsInScope: receipts,
        eventIdsNewestFirst: const [_newest, _target, _older],
        excludedUserIds: const {_sender},
      ),
    );

Future<List<MessageReader>> _readersFrom(
  _FakeMessageReadersRepository repository, {
  List<String> loaded = const [],
}) => GetMessageReadersUseCase(
  repository,
  const MessageReadersPolicy(),
).execute(_message, loadedEventIdsNewestFirst: loaded);

void main() {
  test('the sender and a receipt older than the message are not readers, '
      'a receipt on a newer event is', () async {
    final repository = _repositoryWith([
      _receipt(_sender, _newest),
      _receipt(_alice, _newest),
      _receipt(_bob, _older),
    ]);

    final readers = await _readersFrom(repository);

    expect(readers.map((reader) => reader.userId), [_alice]);
  });

  test('the loaded timeline order reaches the repository', () async {
    final repository = _repositoryWith([]);

    await _readersFrom(repository, loaded: const [_newest, _target]);

    expect(repository.askedOrders, [
      [_newest, _target],
    ]);
  });

  test('only the kept receipts are turned into readers', () async {
    final kept = _receipt(_alice, _target);
    final repository = _repositoryWith([
      kept,
      _receipt(_sender, _target),
      _receipt(_bob, _older),
    ]);

    await _readersFrom(repository);

    final (roomId, receipts) = repository.askedReaders.single;
    expect(roomId, _roomId);
    expect(receipts, [kept]);
  });
}
