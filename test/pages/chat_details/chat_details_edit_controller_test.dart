import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/group_info/repositories/group_info_repository_impl.provider.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/group_info/entities/group_info_changes.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_controller.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_state.dart';

import '../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import 'chat_details_edit_controller_test.mocks.dart';

@GenerateNiceMocks([MockSpec<GroupInfoRepository>()])
void main() {
  const roomId = '!room:example.com';

  late MockGroupInfoRepository repository;
  late FakeScheduledMessageSource scheduled;
  late ProviderContainer container;
  ProviderSubscription<ChatDetailsEditState>? subscription;

  setUp(() {
    repository = MockGroupInfoRepository();
    scheduled = FakeScheduledMessageSource();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        groupInfoRepositoryProvider.overrideWithValue(repository),
        scheduledMessageSourceProvider.overrideWithValue(scheduled),
      ],
    );
  });

  tearDown(() {
    subscription?.close();
    subscription = null;
  });

  ChatDetailsEditController controller() {
    subscription ??= container.listen(
      chatDetailsEditControllerProvider(roomId),
      (_, _) {},
    );
    return container.read(chatDetailsEditControllerProvider(roomId).notifier);
  }

  ChatDetailsEditState state() =>
      container.read(chatDetailsEditControllerProvider(roomId));

  test('build_supportChat_flagsIt', () async {
    // Arrange
    when(repository.supportChatRoomId()).thenReturn(roomId);
    when(repository.isEncrypted(roomId)).thenReturn(true);

    // Act
    final result = state();

    // Assert
    expect(
      result,
      const ChatDetailsEditState(isEncrypted: true, isSupportChat: true),
    );
  });

  test('build_otherRoomIsTheSupportChat_doesNotFlagIt', () async {
    // Arrange
    when(repository.supportChatRoomId()).thenReturn('!support:example.com');

    // Act
    final result = state();

    // Assert
    expect(result.isSupportChat, isFalse);
  });

  test('enableEncryption_success_marksTheRoomEncrypted', () async {
    // Act
    await controller().enableEncryption();

    // Assert
    verify(repository.enableEncryption(roomId)).called(1);
    expect(state().isEncrypted, isTrue);
  });

  test('enableEncryption_group_doesNotCheckScheduledMessages', () async {
    // Act
    await controller().enableEncryption();

    // Assert
    expect(scheduled.supportChecks, 0);
    expect(scheduled.calls, isEmpty);
  });

  test('enableEncryption_refused_throwsAndKeepsItOff', () async {
    // Arrange
    when(repository.enableEncryption(roomId)).thenThrow(Exception('refused'));

    // Act
    final call = controller().enableEncryption();

    // Assert
    await expectLater(call, throwsA(isA<EnableGroupEncryptionException>()));
    expect(state().isEncrypted, isFalse);
  });

  test('save_newAvatarAndName_uploadsThenSetsBoth', () async {
    // Arrange
    final uri = Uri.parse('mxc://example.com/avatar');
    const avatar = AvatarUpload.fromFile(path: '/tmp/a.png', name: 'a.png');
    when(repository.uploadAvatar(avatar)).thenAnswer((_) async => uri);

    // Act
    await controller().save(
      const GroupInfoChanges(
        avatar: GroupAvatarChange.set(avatar),
        name: 'Renamed',
      ),
    );

    // Assert
    verifyInOrder([
      repository.uploadAvatar(avatar),
      repository.setAvatar(roomId, uri),
      repository.setName(roomId, 'Renamed'),
    ]);
    verifyNever(repository.setTopic(any, any));
  });

  test('save_removeAvatar_clearsItWithoutUploading', () async {
    // Act
    await controller().save(
      const GroupInfoChanges(avatar: GroupAvatarChange.remove()),
    );

    // Assert
    verify(repository.setAvatar(roomId, null)).called(1);
    verifyNever(repository.uploadAvatar(any));
  });

  test('save_uploadFails_throwsAndSetsNothing', () async {
    // Arrange
    const avatar = AvatarUpload.fromFile(path: '/tmp/a.png', name: 'a.png');
    when(repository.uploadAvatar(avatar)).thenThrow(Exception('too big'));

    // Act
    final call = controller().save(
      const GroupInfoChanges(
        avatar: GroupAvatarChange.set(avatar),
        topic: 'Topic',
      ),
    );

    // Assert
    await expectLater(call, throwsA(isA<SaveGroupInfoException>()));
    verifyNever(repository.setAvatar(any, any));
    verifyNever(repository.setTopic(any, any));
  });

  test('save_blankName_throwsAndSendsNothing', () async {
    // Act
    final call = controller().save(
      const GroupInfoChanges(name: '   ', topic: 'Topic'),
    );

    // Assert
    await expectLater(call, throwsA(isA<InvalidGroupNameException>()));
    verifyNever(repository.setName(any, any));
    verifyNever(repository.setTopic(any, any));
  });
}
