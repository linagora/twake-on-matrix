import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/room_meetings_controller.dart';

import '../../../data/datasource_impl/thread/thread_account.dart';
import '../../../providers/fake_active_account.dart';

const _lookups = ServerRoute.get('rooms/$teamRoomId/event/');

Future<ThreadAccount> _accountWithCards(
  RecordingHomeserver server, {
  int count = 20,
}) async {
  SharedPreferences.setMockInitialValues({});
  final account = ThreadAccount(
    server,
    storedTeamRoomStates: [
      StrippedStateEvent(
        type: EventTypes.Encryption,
        stateKey: '',
        content: const {'algorithm': 'm.megolm.v1.aes-sha2'},
        senderId: '@other:example.org',
      ),
      for (var i = 0; i < count; i++)
        StrippedStateEvent(
          type: Meeting.contentKey,
          stateKey: 'm$i',
          content: {'event_id': '\$e$i'},
          senderId: '@other:example.org',
        ),
    ],
  );
  await account.start();
  return account;
}

const _cardMessage = <String, Object?>{
  'type': EventTypes.Message,
  'event_id': r'$e0',
  'sender': '@other:example.org',
  'origin_server_ts': 2,
  'room_id': teamRoomId,
  'content': {
    'msgtype': 'm.text',
    'body': 'Roadmap review',
    Meeting.contentKey: {
      'title': 'Roadmap review',
      'start': '2099-12-15T09:00:00Z',
      'end': '2099-12-15T10:00:00Z',
      'all_day': false,
    },
  },
};

class _RateLimitedHomeserver extends RecordingHomeserver {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final call = ServerCall(request);
    if (!call.hits(_lookups)) return super.send(request);
    calls.add(call);
    final body = {
      'errcode': 'M_LIMIT_EXCEEDED',
      'error': 'Too many requests',
      'retry_after_ms': const Duration(minutes: 5).inMilliseconds,
    };
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      429,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stops the card lookups of the account left by a switch', () async {
    final server = RecordingHomeserver()..hold(_lookups);
    final account = await _accountWithCards(server);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: activeAccountOverridesFollowing(),
    );
    container.read(fakeActiveAccountProvider.notifier).set(account);
    container.listen(roomMeetingsControllerProvider(teamRoomId), (_, _) {});
    await pumpEventQueue();

    container.read(fakeActiveAccountProvider.notifier).set(null);
    await pumpEventQueue();
    server
      ..fail(_lookups, ServerError.notFound)
      ..release(_lookups);
    await pumpEventQueue();

    expect(server.callsTo(_lookups), hasLength(10));
  });

  test(
    'reads the cards of the account switched to, with no card or rate limit kept',
    () async {
      final left = _RateLimitedHomeserver();
      final joined = RecordingHomeserver()..answer(_lookups, _cardMessage);
      final first = await _accountWithCards(left, count: 1);
      final second = await _accountWithCards(joined, count: 1);
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: activeAccountOverridesFollowing(),
      );
      final active = container.read(fakeActiveAccountProvider.notifier)
        ..set(first);
      container.listen(roomMeetingsControllerProvider(teamRoomId), (_, _) {});
      await pumpEventQueue();
      final before = container.read(roomMeetingsControllerProvider(teamRoomId));

      active.set(second);
      await pumpEventQueue();

      final after = container.read(roomMeetingsControllerProvider(teamRoomId));
      expect(before.value?.single.meeting, isNull);
      expect(after.value?.single.meeting?.title, 'Roadmap review');
      expect(left.callsTo(_lookups), hasLength(1));
      expect(joined.callsTo(_lookups), hasLength(1));
    },
  );
}
