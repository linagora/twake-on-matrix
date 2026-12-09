import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';
import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.dart';

const _contact = '@alice:server';

class _FakeDirectChatRepository extends Fake implements DirectChatRepository {
  _FakeDirectChatRepository({
    this.liveRoomId,
    this.goneRoomId,
    this.invites = false,
    this.unknown = false,
    this.offline = false,
    this.ignored = false,
    this.ignoredDuringLookup = false,
  });

  final String? liveRoomId;
  final String? goneRoomId;
  final bool invites;
  final bool unknown;
  final bool offline;
  bool ignored;
  final bool ignoredDuringLookup;
  final invitedBack = <String>[];
  var profileAsked = false;

  @override
  String? findDirectChat({required String contactMxId}) => liveRoomId;

  @override
  String? findGoneDirectChat({required String contactMxId}) => goneRoomId;

  @override
  Future<bool> inviteBack({
    required String roomId,
    required String contactMxId,
  }) async {
    if (offline) throw const InviteBackFailedException('offline');
    invitedBack.add(roomId);
    return invites;
  }

  @override
  bool isIgnoredUser({required String contactMxId}) => ignored;

  @override
  Future<bool> isUnknownUser({required String contactMxId}) async {
    profileAsked = true;
    if (ignoredDuringLookup) ignored = true;
    return unknown;
  }
}

void main() {
  test('execute_withLiveDirectChat_returnsItWithoutInviting', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(
      liveRoomId: '!live:server',
      goneRoomId: '!gone:server',
    );

    // Act
    final roomId = await FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(roomId, '!live:server');
    expect(repository.invitedBack, isEmpty);
  });

  test('execute_withoutDirectChat_startsADraft', () async {
    // Arrange
    final repository = _FakeDirectChatRepository();

    // Act
    final roomId = await FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(roomId, isNull);
    expect(repository.invitedBack, isEmpty);
  });

  test('execute_whenTheyAcceptTheInviteBack_reopensTheGoneChat', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(
      goneRoomId: '!gone:server',
      invites: true,
    );

    // Act
    final roomId = await FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(roomId, '!gone:server');
    expect(repository.invitedBack, ['!gone:server']);
  });

  test('execute_whenTheProfileIs404_opensTheGoneChatWithoutInviting', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(
      goneRoomId: '!gone:server',
      invites: true,
      unknown: true,
    );

    // Act
    final roomId = await FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(roomId, '!gone:server');
    expect(repository.invitedBack, isEmpty);
  });

  test('execute_withABlockedPerson_opensTheGoneChatWithoutInviting', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(
      goneRoomId: '!gone:server',
      invites: true,
      ignored: true,
    );

    // Act
    final roomId = await FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(roomId, '!gone:server');
    expect(repository.invitedBack, isEmpty);
  });

  test('execute_whenBlockedDuringTheLookup_invitesNobody', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(
      goneRoomId: '!gone:server',
      invites: true,
      ignoredDuringLookup: true,
    );

    // Act
    final roomId = await FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(roomId, '!gone:server');
    expect(repository.invitedBack, isEmpty);
  });

  test('execute_whenProfileAnswersAndInviteFails_startsADraft', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(goneRoomId: '!gone:server');

    // Act
    final roomId = await FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    expect(roomId, isNull);
    expect(repository.profileAsked, isTrue);
    expect(repository.invitedBack, ['!gone:server']);
  });

  test('execute_whenTheInviteCannotBeSent_throwsInsteadOfADraft', () async {
    // Arrange
    final repository = _FakeDirectChatRepository(
      goneRoomId: '!gone:server',
      offline: true,
    );

    // Act
    final execution = FindDirectChatUseCase(
      repository,
    ).execute(contactMxId: _contact);

    // Assert
    await expectLater(execution, throwsA(isA<InviteBackFailedException>()));
  });
}
