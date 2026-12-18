import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/logging/sentry_tracked_events.dart';
import 'package:twake_chat/utils/push_helper.dart';

import '../fake_client.dart';

const _roomId = '!team:example.com';

/// The event of the push is not on the server (404, nothing in
/// /notifications) or the server never answers.
class _EventApi extends http.BaseClient {
  final inner = FakeMatrixApi();
  bool hang = false;
  bool forbidden = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final path = Uri.decodeFull(request.url.path);
    if (path.endsWith('/notifications')) return _notifications();
    if (path.contains('/event/')) return _event();
    return inner.send(request);
  }

  Future<http.StreamedResponse> _notifications() async {
    if (forbidden) {
      return _json(403, {'errcode': 'M_FORBIDDEN', 'error': 'Forbidden'});
    }
    return _json(200, {'notifications': []});
  }

  Future<http.StreamedResponse> _event() async {
    if (hang) return Completer<http.StreamedResponse>().future;
    return _json(404, {'errcode': 'M_NOT_FOUND', 'error': 'Not found'});
  }

  http.StreamedResponse _json(int status, Map<String, Object?> body) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: {'content-type': 'application/json'},
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final api = _EventApi();
  late Client client;
  final shown = <Map<Object?, Object?>>[];
  final l10n = lookupL10n(const Locale('en'));

  setUpAll(() async {
    sqfliteFfiInit();
    client = await getClient(
      httpClient: api,
      database: await MatrixSdkDatabase.init(
        'push_helper_expected_failure_test',
        database: await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    FakeMatrixApi.client = client;
    pushFetchTiming = (
      budget: const Duration(milliseconds: 600),
      timeout: const Duration(milliseconds: 200),
      retryDelay: const Duration(milliseconds: 50),
    );
  });

  setUp(() {
    shown.clear();
    api.hang = false;
    api.forbidden = false;
    Logs().outputEvents.clear();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'show') {
            shown.add(Map<Object?, Object?>.from(call.arguments as Map));
          }
          return call.method == 'initialize' ? true : null;
        });
  });

  Future<Object?> push({String eventId = r'$e1'}) async {
    try {
      await pushHelper(
        PushNotification.fromJson({
          'devices': [],
          'event_id': eventId,
          'room_id': _roomId,
          'counts': {'unread': 1},
        }),
        client: client,
        l10n: l10n,
      );
    } catch (e) {
      return e;
    }
    return null;
  }

  Iterable<Level> crashLevels() => Logs().outputEvents
      .where(
        (e) =>
            e.title == 'Push Helper has crashed!' ||
            e.title == 'Push Helper could not fetch the event',
      )
      .map((e) => e.level);

  Iterable<LogEvent> trackedLogs() => Logs().outputEvents.where(
    (e) => e.title == SentryTrackedEvents.pushEventFetchFailed.message,
  );

  test('an event the server does not find shows the fallback and is not '
      'reported as a crash', () async {
    final thrown = await push();

    expect(thrown, isNull);
    expect(crashLevels(), isEmpty);
    expect(shown.single['body'], l10n.openAppToReadMessages);
  });

  test('a server that never answers shows the fallback and is not reported '
      'as a crash', () async {
    api.hang = true;

    final thrown = await push();

    expect(thrown, isNull);
    expect(crashLevels(), isEmpty);
    expect(shown.single['body'], l10n.openAppToReadMessages);
  });

  test('any other failure is still logged as wtf, with the fallback and the '
      'rethrow', () async {
    final thrown = await push(eventId: 'error');

    expect(thrown, isA<ArgumentError>());
    expect(crashLevels(), [Level.wtf]);
    expect(shown.single['body'], l10n.openAppToReadMessages);
  });

  test('an event the server does not find is not sent to Sentry', () async {
    await push();

    expect(trackedLogs(), isEmpty);
    expect(shown.single['body'], l10n.openAppToReadMessages);
  });

  test('a server timeout is not sent to Sentry', () async {
    api.hang = true;

    await push();

    expect(trackedLogs(), isEmpty);
    expect(shown.single['body'], l10n.openAppToReadMessages);
  });

  test('an unexpected fetch error is still sent to Sentry, with the '
      'fallback', () async {
    api.forbidden = true;

    await push();

    expect(trackedLogs(), hasLength(1));
    expect(shown.single['body'], l10n.openAppToReadMessages);
  });
}
