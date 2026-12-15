import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/room_meetings_controller.dart';

import '../../../data/datasource_impl/thread/thread_account.dart';
import '../../../providers/fake_active_account.dart';

const _lookups = ServerRoute.get('rooms/$teamRoomId/event/');

Future<ThreadAccount> _accountWithManyCards(RecordingHomeserver server) async {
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
      for (var i = 0; i < 20; i++)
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stops the card lookups of the account left by a switch', () async {
    final server = RecordingHomeserver()..hold(_lookups);
    final account = await _accountWithManyCards(server);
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
}
