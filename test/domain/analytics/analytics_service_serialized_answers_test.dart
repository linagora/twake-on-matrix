import 'package:flutter_test/flutter_test.dart';

import 'support/answer_harness.dart';

void main() {
  late AnswerHarness h;

  setUp(() => h = AnswerHarness());

  group('the last tap wins', () {
    test('Allow pending, then No: off at once, and still off when the Allow '
        'write completes', () async {
      await h.service.start();
      final allow = h.tap(granted: true);
      await pumpEventQueue();
      final no = h.tap(granted: false);
      expect(h.service.granted, isFalse, reason: 'off at once');

      h.store.finish(0);
      await pumpEventQueue();
      expect(h.service.granted, isFalse, reason: 'the Allow write ended');
      await h.store.settleAll();
      await Future.wait([allow, no]);

      await h.expectOff();
    });

    test('Allow pending, then No: the store gets Allow then No, the second '
        'write starting after the first ended', () async {
      await h.service.start();
      final allow = h.tap(granted: true);
      await pumpEventQueue();
      final no = h.tap(granted: false);
      await pumpEventQueue();
      expect(h.store.log, ['start yes'], reason: 'No waits for the Allow');

      h.store.finish(0);
      await pumpEventQueue();
      await h.store.settleAll();
      await Future.wait([allow, no]);

      expect(h.store.log, ['start yes', 'end yes', 'start no', 'end no']);
    });
  });

  test('Allow pending, then No: the Allow succeeds and the No write fails: '
      'the error is thrown and the No still applies here', () async {
    await h.service.start();
    final allow = h.tap(granted: true);
    await pumpEventQueue();
    final (_, noFailed) = h.tapFailing(granted: false);
    await pumpEventQueue();

    h.store.finish(0);
    await pumpEventQueue();
    h.store.fail(1);
    await Future.wait([allow, noFailed]);

    expect(h.service.granted, isFalse);
    expect(h.store.writes.map((c) => c.granted), [true]);
  });

  group('No tapped twice', () {
    test('the first write fails, the second succeeds: off in between and at '
        'the end', () async {
      await h.startGranted();
      final (_, firstFailed) = h.tapFailing(granted: false);
      final second = h.tap(granted: false);
      await pumpEventQueue();

      h.store.fail(0);
      await firstFailed;
      await pumpEventQueue();
      expect(h.service.granted, isFalse, reason: 'off while the 2nd waits');

      await h.store.settleAll();
      await Future.wait([firstFailed, second]);
      await h.expectOff();
    });

    test('both writes fail: the No still applies here', () async {
      await h.startGranted();
      final (_, firstFailed) = h.tapFailing(granted: false);
      final (_, secondFailed) = h.tapFailing(granted: false);
      await pumpEventQueue();

      await h.store.settleAll(failing: true);
      await Future.wait([firstFailed, secondFailed]);

      expect(h.service.granted, isFalse, reason: 'a refusal is kept');
    });
  });

  group('a sync meanwhile', () {
    test('Allow pending, another device\'s Allow synced, the local write '
        'fails: the error is thrown and the synced choice holds', () async {
      await h.startGranted();
      final off = h.tap(granted: false);
      await h.store.settleAll();
      await off;
      final (_, failed) = h.tapFailing(granted: true);
      await pumpEventQueue();

      h.store.echo(
        AnswerHarness.launch.add(const Duration(minutes: 5)).asYes(),
      );
      await h.service.start();
      await h.store.settleAll(failing: true);
      await failed;

      expect(h.service.granted, isTrue, reason: 'the synced Allow');
    });

    test('its own No echoed before the write returns does not cancel an '
        'Allow tapped after it', () async {
      await h.startGranted();
      final no = h.tap(granted: false);
      await pumpEventQueue();
      h.store.echo(h.clock.asNo());
      await h.service.start();
      final allow = h.tap(granted: true);
      await pumpEventQueue();

      await h.store.settleAll();
      await Future.wait([no, allow]);

      expect(h.service.granted, isTrue);
    });

    test('No written, Allow tapped, then the own No echoed: every write ends '
        'well and the Allow holds', () async {
      await h.startGranted();
      final no = h.tap(granted: false);
      final noAt = h.clock;
      await pumpEventQueue();
      final allow = h.tap(granted: true);
      await pumpEventQueue();

      h.store.echo(noAt.asNo());
      await h.service.start();
      await h.store.settleAll();
      await Future.wait([no, allow]);

      expect(h.service.granted, isTrue);
      expect(h.store.writes.map((c) => c.granted), [false, true]);
    });

    test('a failed No kept by the store, then Allow pending and a sync reads '
        'that No again: the Allow holds and no No is written again', () async {
      await h.startGranted();
      final (_, failed) = h.tapFailing(granted: false);
      final noAt = h.clock;
      await pumpEventQueue();
      h.store.fail(0);
      await failed;
      final allow = h.tap(granted: true);
      await pumpEventQueue();

      h.store.echo(noAt.asNo());
      await h.service.start();
      await h.store.settleAll();
      await allow;

      expect(h.service.granted, isTrue);
      expect(h.store.writes.map((c) => c.granted), [true]);
    });

    test('No being written and already read back, then the older yes read '
        'again and the write fails: the No still applies here', () async {
      await h.startGranted();
      final olderYes = h.store.stored!;
      final (_, failed) = h.tapFailing(granted: false);
      await pumpEventQueue();

      h.store.echo(h.clock.asNo());
      await h.service.start();
      h.store.echo(olderYes);
      await h.service.start();
      h.store.fail(0);
      await failed;

      expect(h.service.granted, isFalse);
    });
  });
}
