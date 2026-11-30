import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/exceptions/edit_history_exception.dart';
import 'package:twake_chat/domain/edit_history/repositories/edit_history_repository.dart';
import 'package:twake_chat/domain/edit_history/usecases/get_edit_history_usecase.dart';

class _FakeEditHistoryRepository implements EditHistoryRepository {
  _FakeEditHistoryRepository(this.outcome);

  final Object outcome;
  final asked = <(String, String)>[];

  @override
  Future<List<MessageVersion>> getEdits(String roomId, String eventId) async {
    asked.add((roomId, eventId));
    final result = outcome;
    if (result is List<MessageVersion>) return result;
    throw result;
  }
}

const _roomId = '!room:example.com';
const _eventId = r'$original';
const _author = '@alice:example.com';

MessageVersion _version(String body, int minute, {String sender = _author}) =>
    MessageVersion(
      body: body,
      sentAt: DateTime.utc(2026, 11, 27, 10, minute),
      senderId: sender,
    );

void main() {
  final original = _version('first', 0);

  Future<List<MessageVersion>> historyFrom(_FakeEditHistoryRepository repo) =>
      GetEditHistoryUseCase(
        repo,
      ).execute(roomId: _roomId, eventId: _eventId, original: original);

  test('the versions come newest first, with the original message last, '
      'whatever order the server gives the edits in', () async {
    final repository = _FakeEditHistoryRepository([
      _version('second', 1),
      _version('fourth', 3),
      _version('third', 2),
    ]);

    final versions = await historyFrom(repository);

    expect(versions.map((version) => version.body), [
      'fourth',
      'third',
      'second',
      'first',
    ]);
    expect(repository.asked, [(_roomId, _eventId)]);
  });

  test('an edit sent by someone other than the author is not a version '
      'of the message', () async {
    final repository = _FakeEditHistoryRepository([
      _version('by the author', 1),
      _version('by someone else', 2, sender: '@mallory:example.com'),
    ]);

    final versions = await historyFrom(repository);

    expect(versions.map((version) => version.body), ['by the author', 'first']);
  });

  test('a message with no edit on the server has only its original', () async {
    final versions = await historyFrom(
      _FakeEditHistoryRepository(<MessageVersion>[]),
    );

    expect(versions, [original]);
  });

  test('a load failure reaches the caller as the edit history exception', () {
    const failure = EditHistoryLoadFailedException(_roomId, _eventId);

    expect(
      historyFrom(_FakeEditHistoryRepository(failure)),
      throwsA(same(failure)),
    );
  });
}
