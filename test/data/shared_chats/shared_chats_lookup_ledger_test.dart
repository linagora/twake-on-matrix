import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_lookup_ledger.dart';

const _maxAttempts = 3;
const _confirmedTtl = Duration(hours: 1);
const _retryIn = Duration(seconds: 2);
final _room = _FakeRoom('!a:t');
final _other = _FakeRoom('!b:t');

class _FakeRoom extends Fake implements Room {
  _FakeRoom(this.id);

  @override
  final String id;
}

enum _Operation {
  resolve,
  confirm,
  fail,
  pause,
  rejectSession,
  dispose,
  elapse,
}

class _Model {
  bool resolved = false;
  bool confirmed = false;
  bool cooling = false;
  bool rejected = false;
  bool disposed = false;
  int failures = 0;
  int pauses = 0;

  void apply(_Operation operation) {
    switch (operation) {
      case _Operation.resolve:
        resolved = true;
        confirmed = false;
      case _Operation.confirm:
        resolved = true;
        confirmed = true;
      case _Operation.fail:
        _fail();
      case _Operation.pause:
        _pause();
      case _Operation.rejectSession:
        rejected = true;
      case _Operation.dispose:
        disposed = true;
      case _Operation.elapse:
        _elapse();
    }
  }

  void _fail() {
    failures++;
    if (failures < _maxAttempts && !disposed) cooling = true;
  }

  void _pause() {
    if (!disposed) pauses++;
  }

  void _elapse() {
    if (disposed) return;
    cooling = false;
    pauses = 0;
  }

  bool get shouldAsk =>
      !disposed &&
      !rejected &&
      pauses == 0 &&
      !resolved &&
      !cooling &&
      failures < _maxAttempts;
}

Iterable<List<_Operation>> _sequences(int length) sync* {
  if (length == 0) {
    yield const [];
    return;
  }
  for (final head in _Operation.values) {
    for (final tail in _sequences(length - 1)) {
      yield [head, ...tail];
    }
  }
}

void main() {
  late User member;

  setUp(() {
    member = User('@bob:t', room: _room, membership: 'join');
  });

  void run(FakeAsync async, SharedChatsLookupLedger ledger, _Operation op) {
    switch (op) {
      case _Operation.resolve:
        ledger.resolve(_room);
      case _Operation.confirm:
        ledger.confirm(_room, member);
      case _Operation.fail:
        ledger.fail(_room, _retryIn);
      case _Operation.pause:
        ledger.pause(_retryIn);
      case _Operation.rejectSession:
        ledger.rejectSession();
      case _Operation.dispose:
        ledger.dispose();
      case _Operation.elapse:
        async.elapse(_retryIn);
    }
  }

  test('keeps its invariants over every sequence of up to five steps', () {
    var checked = 0;
    for (var length = 1; length <= 5; length++) {
      for (final sequence in _sequences(length)) {
        fakeAsync((async) {
          final ledger = SharedChatsLookupLedger(_maxAttempts, _confirmedTtl);
          final model = _Model();
          for (final operation in sequence) {
            run(async, ledger, operation);
            model.apply(operation);
            final trace = '$sequence after $operation';

            expect(ledger.shouldAsk(_room), model.shouldAsk, reason: trace);
            expect(ledger.failuresOf(_room), model.failures, reason: trace);
            expect(
              ledger.confirmed(_room) != null,
              model.confirmed,
              reason: trace,
            );
            expect(
              ledger.shouldAsk(_other),
              !model.rejected && !model.disposed && model.pauses == 0,
              reason: trace,
            );
            expect(ledger.failuresOf(_other), 0, reason: trace);
          }
          if (model.disposed) {
            expect(async.nonPeriodicTimerCount, 0, reason: '$sequence');
          }
          ledger.dispose();
          async.flushTimers();
        });
        checked++;
      }
    }
    expect(checked, 19607);
  });

  test('announces when a retry is due', () {
    fakeAsync((async) {
      final ledger = SharedChatsLookupLedger(_maxAttempts, _confirmedTtl);
      var due = 0;
      final subscription = ledger.retryDue.listen((_) => due++);

      ledger.fail(_room, _retryIn);
      async.elapse(_retryIn);
      subscription.cancel();
      ledger.dispose();

      expect(due, 1);
    });
  });

  test('asks again about a confirmed member once the confirmation expires', () {
    fakeAsync((async) {
      final ledger = SharedChatsLookupLedger(_maxAttempts, _confirmedTtl);
      var due = 0;
      final subscription = ledger.retryDue.listen((_) => due++);

      ledger.confirm(_room, User('@bob:t', room: _room, membership: 'join'));
      async.elapse(_confirmedTtl - const Duration(seconds: 1));
      expect(ledger.confirmed(_room), isNotNull);
      expect(ledger.shouldAsk(_room), isFalse);

      async.elapse(const Duration(seconds: 1));
      expect(ledger.confirmed(_room), isNotNull);
      expect(ledger.shouldAsk(_room), isTrue);
      expect(due, 1);

      subscription.cancel();
      ledger.dispose();
    });
  });

  test('holds every lookup until the longest pause ends', () {
    fakeAsync((async) {
      final ledger = SharedChatsLookupLedger(_maxAttempts, _confirmedTtl);
      var due = 0;
      final subscription = ledger.retryDue.listen((_) => due++);

      ledger.pause(const Duration(seconds: 20));
      ledger.pause(const Duration(seconds: 5));
      async.elapse(const Duration(seconds: 6));
      expect(ledger.shouldAsk(_other), isFalse);

      async.elapse(const Duration(seconds: 14));
      expect(ledger.shouldAsk(_other), isTrue);
      expect(due, 2);

      subscription.cancel();
      ledger.dispose();
    });
  });

  test('ends the retry stream once disposed', () async {
    final ledger = SharedChatsLookupLedger(_maxAttempts, _confirmedTtl);
    final ended = expectLater(ledger.retryDue, emitsDone);

    ledger.dispose();

    await ended;
  });
}
