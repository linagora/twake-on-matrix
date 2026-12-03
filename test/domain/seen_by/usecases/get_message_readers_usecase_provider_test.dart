import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';
import 'package:twake_chat/domain/seen_by/exceptions/seen_by_exception.dart';
import 'package:twake_chat/domain/seen_by/usecases/get_message_readers_usecase.provider.dart';

import '../../../providers/fake_active_account.dart';
import '../../usecase/room/send_text_message_interactor_test.mocks.dart';

const _roomId = '!room:example.com';

void main() {
  late MockClient accountA;
  late MockClient accountB;
  late ProviderContainer container;

  Future<List<MessageReader>> loadReaders() => container
      .read(getMessageReadersUseCaseProvider)
      .execute(
        const SeenByMessage(
          roomId: _roomId,
          eventId: r'$target',
          senderId: '@sender:example.com',
        ),
      );

  Future<void> expectRoomNotFound() =>
      expectLater(loadReaders(), throwsA(isA<SeenByRoomNotFoundException>()));

  setUp(() {
    accountA = MockClient();
    accountB = MockClient();
    when(accountA.getRoomById(_roomId)).thenReturn(null);
    when(accountB.getRoomById(_roomId)).thenReturn(null);
    container = ProviderContainer.test(
      overrides: activeAccountOverridesFollowing(),
    );
  });

  test('the readers are read through the active account\'s client', () async {
    container.read(fakeActiveAccountProvider.notifier).set(accountA);

    await expectRoomNotFound();

    verify(accountA.getRoomById(_roomId)).called(1);
  });

  test('after a switch of account the readers are read through the new '
      'active account\'s client', () async {
    container.read(fakeActiveAccountProvider.notifier).set(accountA);
    await expectRoomNotFound();
    container.read(fakeActiveAccountProvider.notifier).set(accountB);

    await expectRoomNotFound();

    verify(accountB.getRoomById(_roomId)).called(1);
    verify(accountA.getRoomById(_roomId)).called(1);
  });
}
