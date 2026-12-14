import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';

class _Account extends Fake implements Client {
  _Account();

  @override
  final String? userID = '@me:example.com';

  @override
  final Map<String, BasicEvent> accountData = {};

  @override
  Future<void>? get accountDataLoading => loaded;

  Future<void>? loaded;

  @override
  final onSync = CachedStreamController<SyncUpdate>();

  final written = <({String userId, String type, Map<String, Object?> body})>[];
  Object? failWith;

  void holds(Map<String, Object?> content) =>
      accountData[analyticsConsentAccountDataType] = BasicEvent(
        type: analyticsConsentAccountDataType,
        content: content,
      );

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> body,
  ) async {
    final failure = failWith;
    if (failure != null) throw failure;
    written.add((userId: userId, type: type, body: body));
  }
}

void main() {
  late _Account account;
  late MatrixAnalyticsConsentStore store;

  setUp(() {
    account = _Account();
    store = MatrixAnalyticsConsentStore(account);
  });

  test('the type is the one of the web client', () {
    expect(analyticsConsentAccountDataType, 'app.twake.chat.analytics_consent');
  });

  group('read', () {
    test('nothing stored: the user was never asked', () async {
      expect(await store.read(), isNull);
    });

    test('a yes with its date', () async {
      account.holds({'granted': true, 'at': '2026-12-10T09:00:00.000Z'});

      final consent = (await store.read())!;

      expect(consent.granted, isTrue);
      expect(consent.at, DateTime.utc(2026, 12, 10, 9));
    });

    test('a no with its date', () async {
      account.holds({'granted': false, 'at': '2026-12-10T09:00:00.000Z'});

      expect((await store.read())!.granted, isFalse);
    });

    for (final content in <String, Map<String, Object?>>{
      'empty content (an answer taken back)': {},
      'granted that is not a boolean': {'granted': 'yes', 'at': '2026-12-10'},
      'granted missing': {'at': '2026-12-10T09:00:00.000Z'},
      'granted as a number': {'granted': 1},
    }.entries) {
      test('${content.key}: the user is still to be asked', () async {
        account.holds(content.value);

        expect(await store.read(), isNull);
      });
    }

    test(
      'a date that is missing or unreadable does not hide the answer',
      () async {
        account.holds({'granted': false, 'at': 'yesterday'});
        expect((await store.read())!.granted, isFalse);

        account.holds({'granted': true});
        expect((await store.read())!.granted, isTrue);
      },
    );

    test('waits for the account data of the first sync to be loaded', () async {
      account.loaded = Future(() {
        account.holds({'granted': true, 'at': '2026-12-10T09:00:00.000Z'});
      });

      expect((await store.read())!.granted, isTrue);
    });

    test('reads again what another device changed', () async {
      account.holds({'granted': true, 'at': '2026-12-10T09:00:00.000Z'});
      expect((await store.read())!.granted, isTrue);

      account.holds({'granted': false, 'at': '2026-12-10T10:00:00.000Z'});

      expect((await store.read())!.granted, isFalse);
    });
  });

  group('write', () {
    test('sets the account data of the user, as the web client does', () async {
      await store.write(
        AnalyticsConsent(granted: true, at: DateTime.utc(2026, 12, 10, 9)),
      );

      final write = account.written.single;
      expect(write.userId, '@me:example.com');
      expect(write.type, 'app.twake.chat.analytics_consent');
      expect(write.body, {'granted': true, 'at': '2026-12-10T09:00:00.000Z'});
    });

    test('the date is written in UTC', () async {
      await store.write(
        AnalyticsConsent(
          granted: false,
          at: DateTime.parse('2026-12-10T10:00:00+01:00'),
        ),
      );

      expect(account.written.single.body, {
        'granted': false,
        'at': '2026-12-10T09:00:00.000Z',
      });
    });

    test('a failure is the caller\'s to see', () async {
      account.failWith = Exception('offline');

      await expectLater(
        store.write(AnalyticsConsent(granted: true, at: DateTime.utc(2026))),
        throwsException,
      );
    });
  });

  group('changes', () {
    late int heard;

    setUp(() {
      heard = 0;
      store.changes.listen((_) => heard++);
    });

    Future<void> syncs(List<BasicEvent>? accountData) async {
      account.onSync.add(SyncUpdate(nextBatch: 'b', accountData: accountData));
      await pumpEventQueue();
    }

    test('a sync with the consent account data is told', () async {
      await syncs([
        BasicEvent(type: analyticsConsentAccountDataType, content: const {}),
      ]);

      expect(heard, 1);
    });

    test('a sync with other account data is not told', () async {
      await syncs([BasicEvent(type: 'm.push_rules', content: const {})]);

      expect(heard, 0);
    });

    test('a sync without account data is not told', () async {
      await syncs(null);

      expect(heard, 0);
    });
  });
}
