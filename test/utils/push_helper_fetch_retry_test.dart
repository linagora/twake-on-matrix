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
/// errors.
class _FlakyEventApi extends http.BaseClient {
  final inner = FakeMatrixApi();
  int failures = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = Uri.decodeFull(request.url.path);
    if (path.contains('/event/')) {
      if (failures > 0) {
        failures--;
        throw http.ClientException('Software caused connection abort');
      }
      final eventId = path.split('/event/').last;
      final body = jsonEncode({
        'event_id': eventId,
        'room_id': _roomId,
        'sender': '@alice:example.com',
        'type': EventTypes.Message,
        'origin_server_ts': DateTime.now().millisecondsSinceEpoch,
        'content': {'msgtype': 'm.text', 'body': 'hello'},
      });
      return http.StreamedResponse(
        Stream.value(utf8.encode(body)),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    return inner.send(request);
  }
}

const _roomId = '!team:example.com';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final api = _FlakyEventApi();
  late Client client;
  final shown = <Map<Object?, Object?>>[];
  final l10n = lookupL10n(const Locale('en'));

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
    final room = Room(id: _roomId, client: client, membership: Membership.join);
    room.setState(
      Event(
        eventId: r'$name',
        stateKey: '',
        type: EventTypes.RoomName,
        content: {'name': 'Team chat'},
        room: room,
        senderId: '@alice:example.com',
        originServerTs: DateTime.now(),
      ),
    );
    client.rooms.add(room);
  });

  setUp(() {
    shown.clear();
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

    expect(shown.single['title'], 'Team chat');
    expect(shown.single['body'], 'hello');
  });

  test('a fetch that keeps failing shows the fallback titled with the room '
      'name', () async {
    api.failures = 100;

    await push();

    expect(shown.single['title'], 'Team chat');
    expect(shown.single['body'], l10n.openAppToReadMessages);
    api.failures = 0;
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('the fallback of a room unknown here says "New message"', () async {
    api.failures = 100;

    await push(roomId: '!unknown:example.com');

    expect(shown.single['title'], l10n.newMessage);
    api.failures = 0;
  }, timeout: const Timeout(Duration(seconds: 30)));
}
