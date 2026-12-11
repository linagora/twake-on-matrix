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
import 'package:twake_chat/utils/push_helper.dart';

import '../fake_client.dart';

/// Answers the event of a push like a homeserver, after [failures] network
/// errors, or a 404 when [notFound].
class _FlakyEventApi extends http.BaseClient {
  final inner = FakeMatrixApi();
  int failures = 0;
  int hangs = 0;
  bool notFound = false;
  bool notificationsHang = false;
  int eventRequests = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = Uri.decodeFull(request.url.path);
    if (path.endsWith('/notifications')) return _notifications();
    if (path.contains('/event/')) return _event(path.split('/event/').last);
    return inner.send(request);
  }

  Future<http.StreamedResponse> _notifications() async {
    if (notificationsHang) return Completer<http.StreamedResponse>().future;
    return _json(200, {'notifications': []});
  }

  Future<http.StreamedResponse> _event(String eventId) async {
    eventRequests++;
    if (notFound) {
      return _json(404, {'errcode': 'M_NOT_FOUND', 'error': 'Not found'});
    }
    if (hangs > 0) {
      hangs--;
      return Completer<http.StreamedResponse>().future;
    }
    if (failures > 0) {
      failures--;
      throw http.ClientException('Software caused connection abort');
    }
    return _json(200, {
      'event_id': eventId,
      'room_id': _roomId,
      'sender': '@alice:example.com',
      'type': EventTypes.Message,
      'origin_server_ts': DateTime.now().millisecondsSinceEpoch,
      'content': {'msgtype': 'm.text', 'body': 'hello'},
    });
  }

  http.StreamedResponse _json(int status, Map<String, Object?> body) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: {'content-type': 'application/json'},
      );
}

const _roomId = '!team:example.com';
const _otherRoomId = '!other:example.com';

const _budget = Duration(milliseconds: 900);
const _timeout = Duration(milliseconds: 300);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final api = _FlakyEventApi();
  late Client client;
  final shown = <Map<Object?, Object?>>[];
  final l10n = lookupL10n(const Locale('en'));

  void addRoom(String id, String name) {
    final room = Room(id: id, client: client, membership: Membership.join);
    room.setState(
      Event(
        eventId: '\$name$id',
        stateKey: '',
        type: EventTypes.RoomName,
        content: {'name': name},
        room: room,
        senderId: '@alice:example.com',
        originServerTs: DateTime.now(),
      ),
    );
    client.rooms.add(room);
  }

  setUpAll(() async {
    sqfliteFfiInit();
    client = await getClient(
      httpClient: api,
      database: await MatrixSdkDatabase.init(
        'push_helper_fetch_retry_test',
        database: await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    FakeMatrixApi.client = client;
    addRoom(_roomId, 'Team chat');
    addRoom(_otherRoomId, 'Other chat');
    pushFetchTiming = (
      budget: _budget,
      timeout: _timeout,
      retryDelay: const Duration(milliseconds: 50),
    );
  });

  setUp(() {
    shown.clear();
    api
      ..failures = 0
      ..hangs = 0
      ..notFound = false
      ..notificationsHang = false
      ..eventRequests = 0;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'show') {
            shown.add(Map<Object?, Object?>.from(call.arguments as Map));
          }
          if (call.method == 'initialize') return true;
          return null;
        });
  });

  var counter = 0;

  Future<void> push({String roomId = _roomId}) async {
    try {
      await pushHelper(
        PushNotification.fromJson({
          'devices': [],
          'event_id': '\$retry${counter++}',
          'room_id': roomId,
          'counts': {'unread': 1},
        }),
        client: client,
        l10n: l10n,
      );
    } catch (_) {}
  }

  test('a fetch that fails once on the network is retried', () async {
    api.failures = 1;

    await push();

    expect(api.eventRequests, 2);
    expect(shown.single['title'], 'Team chat');
    expect(shown.single['body'], 'hello');
  });

  test('a fetch that times out is retried within the budget', () async {
    final timing = pushFetchTiming;
    addTearDown(() => pushFetchTiming = timing);
    pushFetchTiming = (
      budget: const Duration(milliseconds: 900),
      timeout: const Duration(milliseconds: 400),
      retryDelay: const Duration(milliseconds: 100),
    );
    api.hangs = 1;

    await push();

    expect(api.eventRequests, 2);
    expect(shown.single['body'], 'hello');
  });

  test('a fetch that keeps failing shows the fallback titled with the room '
      'name', () async {
    api.failures = 100;

    await push();

    expect(shown.single['title'], 'Team chat');
    expect(shown.single['body'], l10n.openAppToReadMessages);
  });

  test('the fallback of a room unknown here says "New message"', () async {
    api.failures = 100;

    await push(roomId: '!unknown:example.com');

    expect(shown.single['title'], l10n.newMessage);
  });

  test('an event the server does not find is not retried', () async {
    api.notFound = true;
    final elapsed = Stopwatch()..start();

    await push();

    expect(api.eventRequests, 1);
    expect(shown.single['body'], l10n.openAppToReadMessages);
    expect(elapsed.elapsed, lessThan(_timeout));
  });

  test('a fetch that never answers stops at the budget', () async {
    api
      ..notFound = true
      ..notificationsHang = true;
    final elapsed = Stopwatch()..start();

    await push();

    expect(shown.single['body'], l10n.openAppToReadMessages);
    expect(elapsed.elapsed, lessThan(_budget + _timeout));
  });

  test('the fallbacks of two rooms are two notifications', () async {
    api.failures = 100;

    await push();
    await push(roomId: _otherRoomId);

    expect(shown, hasLength(2));
    expect(shown.first['id'], isNot(shown.last['id']));
  });

  test('the fallback of a room replaces its message notification', () async {
    await push();
    api.failures = 100;
    await push();

    expect(shown.last['body'], l10n.openAppToReadMessages);
    expect(shown.first['id'], shown.last['id']);
  });
}
