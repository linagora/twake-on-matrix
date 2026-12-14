import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';

import 'support/answer_harness.dart';

/// A refusal of another device is read while a local Allow is being written:
/// the service writes the refusal again. The sync echo of that Allow, which
/// the refusal superseded, must not grant.
void main() {
  late AnswerHarness h;
  late Future<void> allow;
  late AnalyticsConsent supersededAllow;

  /// The Allow is stored, and the repair write of the refusal is pending.
  setUp(() async {
    h = AnswerHarness();
    await h.service.start();
    allow = h.tap(granted: true);
    supersededAllow = AnalyticsConsent(granted: true, at: h.clock);
    await pumpEventQueue();
    h.store.echo(AnswerHarness.launch.subtract(const Duration(days: 1)).asNo());
    await h.service.start();
    h.store.finish(0);
    await pumpEventQueue();
    expect(h.store.log, ['start yes', 'end yes', 'start no'], reason: 'repair');
  });

  Future<void> readEchoOfSupersededAllow() async {
    h.store.echo(supersededAllow);
    await h.service.start();
  }

  test('the echo of the superseded Allow, read before the repair ends, does '
      'not grant', () async {
    await readEchoOfSupersededAllow();

    await h.expectOff();
    await h.store.settleAll();
    await allow;
  });

  test('the echo of the superseded Allow, read after the repair failed, does '
      'not grant', () async {
    h.store.fail(1);
    await allow;

    await readEchoOfSupersededAllow();

    await h.expectOff();
  });

  test('a genuinely new Allow, with another date, grants', () async {
    await readEchoOfSupersededAllow();
    await h.store.settleAll();
    await allow;

    h.store.echo(h.clock.add(const Duration(minutes: 10)).asYes());
    await h.service.start();

    expect(h.service.granted, isTrue);
  });
}
