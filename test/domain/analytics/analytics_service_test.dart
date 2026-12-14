import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_device_store.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';

import 'support/analytics_fakes.dart';

void main() {
  final launch = DateTime.utc(2026, 12, 10, 9);
  late DateTime clock;
  late FakeConsentStore consent;
  late FakeDeviceStore device;
  late FakeSender sender;

  AnalyticsConsent answer({required bool granted}) =>
      AnalyticsConsent(granted: granted, at: launch);

  AnalyticsService serviceWith({bool hasEndpoint = true}) => AnalyticsService(
    consent: consent,
    device: device,
    sender: hasEndpoint ? sender : null,
    now: () => clock,
  );

  setUp(() {
    clock = launch;
    consent = FakeConsentStore();
    device = FakeDeviceStore();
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

  group('consent answers racing with the sync', () {
    test(
      'a no that cannot be saved never restores a yes older than a no synced meanwhile',
      () async {
        consent.stored = answer(granted: true);
        final service = serviceWith();
        await service.start();
        consent.writeGate = Completer();
        final local = service.answer(granted: false);
        final failed = expectLater(local, throwsException);
        await pumpEventQueue();

        consent.stored = answer(granted: false); // the same no, from a device
        await service.start();
        consent.failWritesWith = Exception('offline');
        consent.writeGate!.complete();
        await failed;

        service.track('later');
        await service.flush();
        expect(service.granted, isFalse);
        expect(sender.batches, isEmpty);
      },
    );

    test(
      'a yes that completes after a no synced meanwhile stays refused',
      () async {
        final service = serviceWith();
        await service.start();
        consent.writeGate = Completer();
        final local = service.answer(granted: true);
        await pumpEventQueue();

        consent.stored = answer(granted: false);
        await service.start();
        consent.writeGate!.complete();
        await local;

        service.track('later');
        await service.flush();
        expect(service.granted, isFalse);
        expect(sender.batches, isEmpty, reason: 'no analytics_consent_given');
      },
    );

    test(
      'a yes stored over a no synced meanwhile leaves a no in the store',
      () async {
        final service = serviceWith();
        await service.start();
        consent.writeGate = Completer();
        final local = service.answer(granted: true);
        await pumpEventQueue();

        consent.stored = answer(granted: false); // from another device
        await service.start();
        consent.writeGate!.complete();
        await local;

        expect(consent.stored!.granted, isFalse, reason: 'the next sync reads');
        await service.start();
        expect(service.granted, isFalse);
      },
    );

    test(
      'a yes given over an earlier no holds when that old no is read again',
      () async {
        consent.stored = answer(granted: false);
        final service = serviceWith();
        await service.start();
        clock = launch.add(const Duration(minutes: 1));
        consent.writeGate = Completer();
        final local = service.answer(granted: true);
        await pumpEventQueue();

        await service.start(); // a sync reads the old no, not yet replaced
        consent.writeGate!.complete();
        await local;

        expect(service.granted, isTrue);
        expect(consent.stored!.granted, isTrue);
        await service.flush();
        expect(sender.batches.single.single.name, 'analytics_consent_given');
      },
    );
  });

  group('reads that answer the old consent until the sync echoes a write', () {
    late SyncedConsentStore synced;

    /// A user who said yes before, on a service that has read it.
    Future<AnalyticsService> grantedBefore() async {
      consent = synced = SyncedConsentStore(
        AnalyticsConsent(
          granted: true,
          at: clock.subtract(const Duration(days: 1)),
        ),
      );
      final service = serviceWith();
      await service.start();
      expect(service.granted, isTrue);
      return service;
    }

    Future<void> expectSilent(AnalyticsService service) async {
      service.track('later');
      await service.flush();
      expect(service.granted, isFalse, reason: 'the user said no');
      expect(sender.batches, isEmpty);
    }

    test(
      'an old yes read while a no is being written changes nothing',
      () async {
        final service = await grantedBefore();
        synced.writeGate = Completer();
        final no = service.answer(granted: false);
        await pumpEventQueue();

        await service.start();
        await expectSilent(service);

        synced.writeGate!.complete();
        await no;
        await expectSilent(service);
      },
    );

    test('an old yes read after a no was written changes nothing', () async {
      final service = await grantedBefore();
      await service.answer(granted: false);

      await service.start();
      await expectSilent(service);

      synced.echo();
      await service.start();
      await expectSilent(service);
    });

    test('a newer yes of another device is accepted after a no', () async {
      final service = await grantedBefore();
      await service.answer(granted: false);
      await service.start();

      synced.echo(
        AnalyticsConsent(
          granted: true,
          at: clock.add(const Duration(minutes: 1)),
        ),
      );
      await service.start();
      service.track('now');
      await service.flush();

      expect(service.granted, isTrue);
      expect(sender.batches.single.single.name, 'now');
    });

    test('a newer yes of this device is accepted after a no', () async {
      final service = await grantedBefore();
      await service.answer(granted: false);
      await service.start();

      clock = clock.add(const Duration(minutes: 1));
      await service.answer(granted: true);
      synced.echo();
      await service.start();
      await service.flush();

      expect(service.granted, isTrue);
      expect(sender.batches.single.single.name, 'analytics_consent_given');
    });

    test('a no that could not be saved leaves the stored yes in effect, '
        'read again or not', () async {
      final service = await grantedBefore();
      synced.writeGate = Completer();
      final failed = expectLater(
        service.answer(granted: false),
        throwsException,
      );
      await pumpEventQueue();
      await service.start();
      synced.failWritesWith = Exception('offline');
      synced.writeGate!.complete();
      await failed;

      expect(service.granted, isTrue);
      await service.start();
      expect(service.granted, isTrue);
    });

    /// A service that read [before], then the user says yes here.
    Future<AnalyticsService> yesOver(AnalyticsConsent? before) async {
      consent = synced = SyncedConsentStore(before);
      final service = serviceWith();
      await service.start();
      await service.answer(granted: true);
      return service;
    }

    final oldNo = AnalyticsConsent(
      granted: false,
      at: launch.subtract(const Duration(days: 30)),
    );

    test('a no, then a yes a second later, holds when the sync echoes the no '
        'first, and when it echoes the yes', () async {
      synced = SyncedConsentStore();
      consent = synced;
      final service = serviceWith();
      await service.start();
      await service.answer(granted: false);
      clock = clock.add(const Duration(seconds: 1));
      await service.answer(granted: true);

      synced.echo(synced.writes.first);
      await service.start();
      expect(service.granted, isTrue);
      await service.flush();
      expect(sender.batches.single.single.name, 'analytics_consent_given');

      synced.echo(synced.writes.last);
      await service.start();
      expect(service.granted, isTrue);
    });

    for (final before in <String, AnalyticsConsent?>{
      'a long stored no': oldNo,
      'nothing stored': null,
    }.entries) {
      test('a yes over ${before.key} holds when the store is read again '
          'before it echoes the yes', () async {
        final service = await yesOver(before.value);

        await service.start();
        expect(service.granted, isTrue);
        await service.flush();
        expect(sender.batches.single.single.name, 'analytics_consent_given');

        synced.echo();
        await service.start();
        expect(service.granted, isTrue);
      });

      test('a refusal of another device, read after a yes over '
          '${before.key}, revokes it even when older than the yes', () async {
        final service = await yesOver(before.value);

        synced.echo(
          AnalyticsConsent(
            granted: false,
            at: launch.subtract(const Duration(days: 1)),
          ),
        );
        await service.start();

        await expectSilent(service);
      });
    }

    test(
      'the own no read back, in UTC, does not cancel a yes being written',
      () async {
        clock = DateTime(2026, 12, 10, 9); // as DateTime.now(): not UTC
        final service = await grantedBefore();
        await service.answer(granted: false);

        clock = clock.add(const Duration(minutes: 1));
        synced.writeGate = Completer();
        final yes = service.answer(granted: true);
        await pumpEventQueue();
        synced.echo(synced.writes.single); // the no, its date now in UTC
        await service.start();
        synced.writeGate!.complete();
        await yes;

        expect(synced.writes.map((c) => c.granted), [
          false,
          true,
        ], reason: 'the no is not written again over the yes');
        expect(service.granted, isTrue);
        await service.flush();
        expect(sender.batches.single.single.name, 'analytics_consent_given');
      },
    );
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

  group('a consent that cannot be written', () {
    test('a yes that fails leaves the user unanswered, nothing is sent, '
        'and the failure reaches the caller', () async {
      final service = serviceWith();
      await service.start();
      consent.failWritesWith = Exception('offline');

      await expectLater(service.answer(granted: true), throwsException);
      service.track('later');
      await service.flush();

      expect(service.granted, isFalse);
      expect(service.needsAsking, isTrue);
      expect(consent.stored, isNull);
      expect(sender.batches, isEmpty);
    });

    test('a no that fails keeps the yes in effect, as it is stored, '
        'and the failure reaches the caller', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      consent.failWritesWith = Exception('offline');

      await expectLater(service.answer(granted: false), throwsException);
      service.track('later');
      await service.flush();

      expect(service.granted, isTrue);
      expect(consent.stored!.granted, isTrue);
      expect(sender.batches.expand((b) => b).map((e) => e.name), ['later']);
    });
  });

  group('a consent revoked while a batch waits for its token', () {
    test(
      'the batch already handed to the sender is no longer allowed',
      () async {
        consent.stored = answer(granted: true);
        final service = serviceWith();
        await service.start();
        sender.gate = Completer<void>();
        service.track('waiting');
        final flushing = service.flush();
        await pumpEventQueue();
        expect(sender.stillAllowed.single(), isTrue);

        await service.answer(granted: false);

        expect(sender.stillAllowed.single(), isFalse);
        sender.gate!.complete();
        await flushing;
      },
    );

    test('a later yes does not bring the old batch back', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      sender.gate = Completer<void>();
      service.track('waiting');
      final flushing = service.flush();
      await pumpEventQueue();

      await service.answer(granted: false);
      await service.answer(granted: true);

      expect(sender.stillAllowed.first(), isFalse);
      sender.gate!.complete();
      await flushing;
    });

    test('a batch sent while the consent holds stays allowed', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      service.track('one');
      await service.flush();

      expect(sender.stillAllowed.single(), isTrue);
    });

    test('another device saying no counts as a revocation', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      sender.gate = Completer<void>();
      service.track('waiting');
      final flushing = service.flush();
      await pumpEventQueue();

      consent.stored = answer(granted: false);
      await service.start();

      expect(sender.stillAllowed.single(), isFalse);
      sender.gate!.complete();
      await flushing;
    });
  });

  group('another device changes the consent', () {
    test('a no read again drops what waits and forgets the visit', () async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      service.track('waiting');
      await pumpEventQueue();
      expect(device.visit, isNotNull);

      consent.stored = answer(granted: false);
      await service.start();
      await service.flush();

      expect(service.granted, isFalse);
      expect(sender.batches, isEmpty);
      expect(device.visit, isNull);
    });

    test('a yes read again starts the measurement', () async {
      consent.stored = answer(granted: false);
      final service = serviceWith();
      await service.start();

      consent.stored = AnalyticsConsent(
        granted: true,
        at: launch.add(const Duration(minutes: 1)),
      );
      await service.start();
      service.track('now');
      await service.flush();

      expect(sender.batches.single.single.name, 'now');
    });
  });

  group('visit', () {
    final uuidV4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    Future<AnalyticsService> granted() async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      return service;
    }

    Future<String> sendOneAt(AnalyticsService service, DateTime at) async {
      clock = at;
      service.track('event');
      await service.flush();
      return sender.visits.last;
    }

    test('a batch carries a random UUID v4, kept on the device', () async {
      final service = await granted();

      final visit = await sendOneAt(service, launch);

      expect(visit, matches(uuidV4));
      expect(device.visit!.id, visit);
    });

    test('every event of the same hour belongs to the same visit', () async {
      final service = await granted();

      final first = await sendOneAt(service, launch);
      final second = await sendOneAt(
        service,
        launch.add(const Duration(minutes: 20)),
      );

      expect(second, first);
    });

    test(
      'the idle time counts from the last event, not from the first',
      () async {
        final service = await granted();

        final first = await sendOneAt(service, launch);
        await sendOneAt(service, launch.add(const Duration(minutes: 29)));
        await sendOneAt(service, launch.add(const Duration(minutes: 58)));
        final last = await sendOneAt(
          service,
          launch.add(const Duration(minutes: 87)),
        );

        expect(last, first);
      },
    );

    test('30 minutes without an event keep the visit, 31 renew it', () async {
      final service = await granted();

      final first = await sendOneAt(service, launch);
      final kept = await sendOneAt(
        service,
        launch.add(const Duration(minutes: 30)),
      );
      final renewed = await sendOneAt(
        service,
        launch.add(const Duration(minutes: 61)),
      );

      expect(kept, first);
      expect(renewed, isNot(first));
      expect(renewed, matches(uuidV4));
    });

    test('the next launch within 30 minutes finds the same visit', () async {
      final first = await sendOneAt(await granted(), launch);

      final again = await sendOneAt(
        await granted(),
        launch.add(const Duration(minutes: 10)),
      );

      expect(again, first);
    });

    test('a visit of the device that is too old is not reused', () async {
      device.visit = AnalyticsVisit(
        id: '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b',
        lastAt: launch.subtract(const Duration(hours: 2)),
      );

      final visit = await sendOneAt(await granted(), launch);

      expect(visit, isNot('3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b'));
    });

    test('a no forgets the visit, a later yes starts another', () async {
      final service = await granted();
      final before = await sendOneAt(service, launch);

      await service.answer(granted: false);
      expect(device.visit, isNull);
      await service.answer(granted: true);
      final after = await sendOneAt(
        service,
        launch.add(const Duration(minutes: 1)),
      );

      expect(after, isNot(before));
    });

    test('a storage that refuses still gives a visit, in memory', () async {
      device.failWrites = true;
      final service = await granted();

      final first = await sendOneAt(service, launch);
      final second = await sendOneAt(
        service,
        launch.add(const Duration(minutes: 1)),
      );

      expect(first, matches(uuidV4));
      expect(second, first);
    });
  });

  group('settings snapshot', () {
    const preferences = DisplayPreferencesState(
      searchStyle: ChatListSearchStyle.collapsing,
    );

    Future<AnalyticsService> granted() async {
      consent.stored = answer(granted: true);
      final service = serviceWith();
      await service.start();
      return service;
    }

    Future<List<String>> snapshotsSent(AnalyticsService service) async {
      await service.trackSettingsSnapshot(
        preferences,
        os: 'ios',
        language: 'fr',
      );
      await service.flush();
      return [
        for (final batch in sender.batches)
          for (final event in batch)
            if (event.name == 'settings_snapshot') event.name,
      ];
    }

    test('is sent with the choices once consent is granted', () async {
      final service = await granted();

      await service.trackSettingsSnapshot(
        preferences,
        os: 'ios',
        language: 'fr',
      );
      await service.flush();

      final event = sender.batches.single.single;
      expect(event.name, 'settings_snapshot');
      expect(event.properties['searchStyle'], 'collapsing');
      expect(event.properties['os'], 'ios');
      expect(event.properties['language'], 'fr');
    });

    test('the week told is kept on the device, ISO 8601', () async {
      final service = await granted();

      await snapshotsSent(service);

      expect(device.snapshotWeek, '2026-W50');
    });

    test('is sent once a week, not once a launch', () async {
      final service = await granted();
      await snapshotsSent(service);

      expect(await snapshotsSent(service), hasLength(1));
      final nextLaunch = await granted();
      clock = launch.add(const Duration(days: 3));
      expect(await snapshotsSent(nextLaunch), hasLength(1));
    });

    test('is sent again the next ISO week', () async {
      final service = await granted();
      await snapshotsSent(service);

      clock = DateTime.utc(2026, 12, 14, 8); // the Monday of week 51
      expect(await snapshotsSent(service), hasLength(2));
      expect(device.snapshotWeek, '2026-W51');
    });

    test('the ISO year is the one of the Thursday of the week', () async {
      final service = await granted();

      clock = DateTime.utc(2027, 1, 1, 8); // a Friday of 2026-W53
      await snapshotsSent(service);
      expect(device.snapshotWeek, '2026-W53');

      clock = DateTime.utc(2027, 1, 4, 8); // the Monday of 2027-W01
      await snapshotsSent(service);
      expect(device.snapshotWeek, '2027-W01');
    });

    test('a week already told on the device is not told again', () async {
      device.snapshotWeek = '2026-W50';
      final service = await granted();

      expect(await snapshotsSent(service), isEmpty);
    });

    test('is not sent without consent, and the week is not used up', () async {
      final service = serviceWith();
      await service.start();

      expect(await snapshotsSent(service), isEmpty);
      expect(device.snapshotWeek, isNull);
    });

    test('a yes given later sends it if the week was not told', () async {
      final service = serviceWith();
      await service.start();
      await snapshotsSent(service);

      await service.answer(granted: true);

      expect(await snapshotsSent(service), hasLength(1));
    });

    test('a storage that cannot keep the week sends nothing', () async {
      device.failWrites = true;
      final service = await granted();

      expect(await snapshotsSent(service), isEmpty);
    });

    test('two requests at once send one snapshot', () async {
      final service = await granted();

      await Future.wait([
        service.trackSettingsSnapshot(preferences, os: 'ios', language: 'fr'),
        service.trackSettingsSnapshot(preferences, os: 'ios', language: 'fr'),
      ]);
      await service.flush();

      expect(sender.batches.expand((b) => b), hasLength(1));
    });
  });
}
