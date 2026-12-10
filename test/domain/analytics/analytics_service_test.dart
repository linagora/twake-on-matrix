import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';

import 'support/analytics_fakes.dart';

void main() {
  final launch = DateTime.utc(2026, 12, 10, 9);
  late FakeConsentStore consent;
  late FakeSender sender;

  AnalyticsConsent answer({required bool granted}) =>
      AnalyticsConsent(granted: granted, at: launch);

  AnalyticsService serviceWith({bool hasEndpoint = true}) => AnalyticsService(
    consent: consent,
    sender: hasEndpoint ? sender : null,
    now: () => launch,
  );

  setUp(() {
    consent = FakeConsentStore();
    sender = FakeSender();
  });

  group('consent', () {
    test('never asked: nothing is sent and the user is to be asked', () async {
      final service = serviceWith();
      await service.start();

      service.track('anything');
      await service.flush();

      expect(service.needsAsking, isTrue);
      expect(sender.batches, isEmpty);
    });

    test('granted: events are sent', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();

      service.track('anything', {'a': 1});
      await service.flush();

      expect(service.needsAsking, isFalse);
      final event = sender.batches.single.single;
      expect(event.name, 'anything');
      expect(event.properties, {'a': 1});
      expect(event.at, launch);
    });

    test(
      'refused: nothing is sent, nothing waits, nobody asks again',
      () async {
        consent.stored = answer(granted: false);
        final service = serviceWith();
        await service.start();

        service.track('anything');
        await service.flush();

        expect(service.needsAsking, isFalse);
        expect(sender.batches, isEmpty);
      },
    );

    test('a yes is written to the account data, then announced', () async {
      final service = serviceWith();
      await service.start();

      await service.answer(granted: true);
      await service.flush();

      expect(consent.writes.single.granted, isTrue);
      expect(service.needsAsking, isFalse);
      final event = sender.batches.single.single;
      expect(event.name, 'analytics_consent_given');
      expect(event.properties, isEmpty);
    });

    test('a no is written and sends nothing at all', () async {
      final service = serviceWith();
      await service.start();

      await service.answer(granted: false);
      await service.flush();

      expect(consent.writes.single.granted, isFalse);
      expect(service.needsAsking, isFalse);
      expect(sender.batches, isEmpty);
    });

    test('yes then no drops what was waiting', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      service.track('waiting');

      await service.answer(granted: false);
      await service.flush();

      expect(sender.batches, isEmpty);
      expect(consent.stored!.granted, isFalse);
    });

    test('after a no, later events are dropped too', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      await service.answer(granted: false);

      service.track('later');
      await service.flush();

      expect(sender.batches, isEmpty);
    });
  });

  group('no side service in the well-known', () {
    test('nothing is sent and the user is not asked', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith(hasEndpoint: false);
      await service.start();

      service.track('anything');
      await service.flush();

      expect(service.needsAsking, isFalse);
      expect(sender.batches, isEmpty);
    });

    test('never asked and no endpoint: still not asked', () async {
      final service = serviceWith(hasEndpoint: false);
      await service.start();

      expect(service.needsAsking, isFalse);
      expect(consent.writes, isEmpty);
    });
  });

  group('batching', () {
    test('events of a few seconds go in one request, every 5 s', () {
      fakeAsync((async) {
        consent.stored = answer(granted: true);
        final service = serviceWith();
        service.start();
        async.flushMicrotasks();

        service.track('one');
        async.elapse(const Duration(seconds: 1));
        service.track('two');
        async.elapse(const Duration(seconds: 3));
        expect(sender.batches, isEmpty);

        async.elapse(const Duration(seconds: 2));
        expect(sender.batches, hasLength(1));
        expect(sender.batches.single.map((e) => e.name), ['one', 'two']);

        async.elapse(const Duration(seconds: 30));
        expect(sender.batches, hasLength(1), reason: 'nothing left to send');
      });
    });

    test('going to the background sends what waits at once', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      service
        ..track('one')
        ..track('two');

      await service.onBackground();

      expect(sender.batches.single.map((e) => e.name), ['one', 'two']);
    });

    test(
      'going to the background with nothing waiting sends nothing',
      () async {
        consent.stored = answer(granted: true);
        final service = serviceWith();
        await service.start();

        await service.onBackground();

        expect(sender.batches, isEmpty);
      },
    );
  });

  group('a failed send', () {
    for (final failure in <String, Object>{
      'network error': Exception('offline'),
      'rate limit (429)': StateError('429'),
    }.entries) {
      test('${failure.key}: no exception, the batch is dropped', () async {
        consent.stored = answer(granted: true);
        final service = serviceWith();
        await service.start();
        sender.failWith = failure.value;
        service.track('lost');

        await expectLater(service.flush(), completes);

        sender.failWith = null;
        await service.flush();
        expect(sender.batches, hasLength(1), reason: 'not sent again');
      });
    }
  });

  group('settings snapshot', () {
    const preferences = DisplayPreferencesState(
      searchStyle: ChatListSearchStyle.collapsing,
    );

    test('is sent once per launch once consent is granted', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();

      service
        ..trackSettingsSnapshot(preferences, os: 'ios', language: 'fr')
        ..trackSettingsSnapshot(preferences, os: 'ios', language: 'fr');
      await service.flush();

      final events = sender.batches.single;
      expect(events.map((e) => e.name), ['settings_snapshot']);
      expect(events.single.properties['searchStyle'], 'collapsing');
      expect(events.single.properties['os'], 'ios');
      expect(events.single.properties['language'], 'fr');
    });

    test('is not sent without consent', () async {
      final service = serviceWith();
      await service.start();

      service.trackSettingsSnapshot(preferences, os: 'ios', language: 'fr');
      await service.flush();

      expect(sender.batches, isEmpty);
    });
  });
}
