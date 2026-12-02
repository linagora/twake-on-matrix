import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/exceptions/edit_history_exception.dart';
import 'package:twake_chat/domain/edit_history/usecases/get_edit_history_usecase.provider.dart';

import '../../../providers/fake_active_account.dart';
import '../../usecase/room/send_text_message_interactor_test.mocks.dart';

const _roomId = '!room:example.com';

void main() {
  late MockClient accountA;
  late MockClient accountB;
  late ProviderContainer container;

  Future<List<MessageVersion>> loadHistory() => container
      .read(getEditHistoryUseCaseProvider)
      .execute(
        roomId: _roomId,
        eventId: r'$original',
        original: MessageVersion(
          body: 'original',
          sentAt: DateTime(2026),
          senderId: '@alice:example.com',
        ),
      );

  Future<void> expectRoomNotFound() => expectLater(
    loadHistory(),
    throwsA(isA<EditHistoryRoomNotFoundException>()),
  );

  setUp(() {
    accountA = MockClient();
    accountB = MockClient();
    when(accountA.getRoomById(_roomId)).thenReturn(null);
    when(accountB.getRoomById(_roomId)).thenReturn(null);
    container = ProviderContainer.test(
      overrides: activeAccountOverridesFollowing(),
    );
  });

  test('the history is read through the active account\'s client', () async {
    container.read(fakeActiveAccountProvider.notifier).set(accountA);

    await expectRoomNotFound();

    verify(accountA.getRoomById(_roomId)).called(1);
  });

  test('after a switch of account the history is read through the new '
      'active account\'s client', () async {
    container.read(fakeActiveAccountProvider.notifier).set(accountA);
    await expectRoomNotFound();
    container.read(fakeActiveAccountProvider.notifier).set(accountB);

    await expectRoomNotFound();

    verify(accountB.getRoomById(_roomId)).called(1);
    verify(accountA.getRoomById(_roomId)).called(1);
  });
}
