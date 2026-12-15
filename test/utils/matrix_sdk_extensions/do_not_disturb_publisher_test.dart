import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/presence/sources/do_not_disturb_publish_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/do_not_disturb_publisher.dart';

class _OwnPresence implements DoNotDisturbPublishSource {
  final rule = StreamController<void>.broadcast();
  bool muted = false;
  final published = <bool>[];
  Object? error;

  @override
  Stream<void> watchDoNotDisturbRule() => rule.stream;

  @override
  Future<void> publishDoNotDisturb() async {
    published.add(muted);
    final error = this.error;
    if (error != null) throw error;
  }

  void setMuted({required bool muted}) {
    this.muted = muted;
    rule.add(null);
  }
}

Future<List<Object>> uncaughtErrorsOf(Future<void> Function() body) async {
  final errors = <Object>[];
  await runZonedGuarded(body, (error, _) => errors.add(error));
  return errors;
}

void main() {
  late _OwnPresence ownPresence;
  late DoNotDisturbPublisher publisher;

  setUp(() {
    ownPresence = _OwnPresence();
    publisher = DoNotDisturbPublisher(ownPresence);
    addTearDown(publisher.cancel);
  });

  test('publishes nothing before the rule is read', () async {
    publisher.start();
    await pumpEventQueue();

    expect(ownPresence.published, isEmpty);
  });

  test('publishes each value of the rule', () async {
    publisher.start();

    ownPresence.setMuted(muted: false);
    await pumpEventQueue();
    ownPresence.setMuted(muted: true);
    await pumpEventQueue();
    ownPresence.setMuted(muted: false);
    await pumpEventQueue();

    expect(ownPresence.published, [false, true, false]);
  });

  test('publishes again after a failure', () async {
    ownPresence.error = Exception('no network');
    publisher.start();
    ownPresence.setMuted(muted: false);
    await pumpEventQueue();

    ownPresence.error = null;
    ownPresence.setMuted(muted: false);
    await pumpEventQueue();

    expect(ownPresence.published, [false, false]);
  });

  test('lets a programming error through', () async {
    ownPresence.error = StateError('bug');

    final errors = await uncaughtErrorsOf(() async {
      publisher.start();
      ownPresence.setMuted(muted: false);
      await pumpEventQueue();
    });

    expect(errors, [isA<StateError>()]);
  });

  test('keeps publishing after the rule fails to be read', () async {
    final errors = await uncaughtErrorsOf(() async {
      publisher.start();
      ownPresence.rule.addError(Exception('database closed'));
      await pumpEventQueue();
      ownPresence.setMuted(muted: true);
      await pumpEventQueue();
    });

    expect(errors, isEmpty);
    expect(ownPresence.published, [true]);
  });

  test('lets a programming error of the rule through', () async {
    final errors = await uncaughtErrorsOf(() async {
      publisher.start();
      ownPresence.rule.addError(StateError('bug'));
      await pumpEventQueue();
    });

    expect(errors, [isA<StateError>()]);
  });

  test('publishes nothing once cancelled', () async {
    publisher.start();
    ownPresence.setMuted(muted: false);
    await pumpEventQueue();
    await publisher.cancel();

    ownPresence.setMuted(muted: true);
    await pumpEventQueue();

    expect(ownPresence.published, [false]);
    expect(ownPresence.rule.hasListener, isFalse);
  });
}
