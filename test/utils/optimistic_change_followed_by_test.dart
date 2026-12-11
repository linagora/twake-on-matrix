import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/optimistic_action.dart';

void main() {
  late List<String> calls;

  OptimisticChange change({bool refused = false}) => OptimisticChange(
    apply: () async => calls.add('apply'),
    send: () async {
      calls.add('send');
      if (refused) throw Exception('refused');
    },
    rollback: () async => calls.add('rollback'),
  );

  setUp(() => calls = []);

  test('runs the follow-up once the server took the change', () async {
    final followed = change().followedBy(() async => calls.add('after'));

    await followed.apply();
    await followed.send();

    expect(calls, ['apply', 'send', 'after']);
  });

  test('skips the follow-up when the server refuses the change', () async {
    final followed = change(
      refused: true,
    ).followedBy(() async => calls.add('after'));

    await expectLater(followed.send(), throwsException);
    await followed.rollback();

    expect(calls, ['send', 'rollback']);
  });
}
