import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/optimistic_action.dart';

void main() {
  late List<String> calls;

  OptimisticChange change() => OptimisticChange(
    apply: () async => calls.add('apply'),
    send: () async => calls.add('send'),
    rollback: () async => calls.add('rollback'),
  );

  setUp(() => calls = []);

  test('runs the step before sending the change', () async {
    final preceded = change().precededBy(() async => calls.add('before'));

    await preceded.apply();
    await preceded.send();

    expect(calls, ['apply', 'before', 'send']);
  });

  test('fails without sending when the step before fails', () async {
    final preceded = change().precededBy(() async {
      calls.add('before');
      throw Exception('refused');
    });

    await expectLater(preceded.send(), throwsException);
    await preceded.rollback();

    expect(calls, ['before', 'rollback']);
  });

  test('a send-only change shows nothing and undoes nothing', () async {
    final sendOnly = OptimisticChange.sendOnly(() async => calls.add('send'));

    await sendOnly.apply();
    await sendOnly.send();
    await sendOnly.rollback();

    expect(calls, ['send']);
  });
}
