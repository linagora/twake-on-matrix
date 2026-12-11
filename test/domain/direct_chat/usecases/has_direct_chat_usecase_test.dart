import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/direct_chat/repositories/direct_chat_repository_impl.provider.dart';
import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';
import 'package:twake_chat/domain/direct_chat/usecases/has_direct_chat_usecase.dart';
import 'package:twake_chat/widgets/contacts/people_search_providers.dart';

const _contact = '@alice:server';

class _FakeDirectChatRepository extends Fake implements DirectChatRepository {
  _FakeDirectChatRepository({this.liveRoomId, this.goneRoomId});

  final String? liveRoomId;
  final String? goneRoomId;
  final invitedBack = <String>[];

  @override
  String? findDirectChat({required String contactMxId}) => liveRoomId;

  @override
  String? findGoneDirectChat({required String contactMxId}) => goneRoomId;

  @override
  Future<bool> inviteBack({
    required String roomId,
    required String contactMxId,
  }) async {
    invitedBack.add(roomId);
    return true;
  }

  @override
  Future<bool> isUnknownUser({required String contactMxId}) async => false;
}

void main() {
  test('execute_withLiveDirectChat_isTrue', () {
    // Arrange
    final repository = _FakeDirectChatRepository(liveRoomId: '!live:server');

    // Act
    final hasChat = HasDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(hasChat, isTrue);
  });

  test('hasDirectChat_withAChatThePersonLeft_invitesNobody', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(goneRoomId: '!gone:server');
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [directChatRepositoryProvider.overrideWithValue(repository)],
    );

    // Act
    final hasChat = await container.read(
      hasDirectChatProvider(_contact).future,
    );

    // Assert
    expect(hasChat, isFalse);
    expect(repository.invitedBack, isEmpty);
  });
}
