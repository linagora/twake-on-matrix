import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/direct_chat/repositories/direct_chat_repository_impl.provider.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';
import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.dart';
import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_controller.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_state.dart';

class _FakeDirectChatRepository extends Fake implements DirectChatRepository {
  final rooms = <String, String>{};
  Object? error;

  @override
  String? findDirectChat({required String contactMxId}) {
    final failure = error;
    if (failure != null) throw failure;
    return rooms[contactMxId];
  }

  @override
  String? findGoneDirectChat({required String contactMxId}) => null;
}

class _PendingFindDirectChatUseCase extends Fake
    implements FindDirectChatUseCase {
  final lookups = <Completer<String?>>[];

  @override
  Future<String?> execute({required String contactMxId}) {
    final lookup = Completer<String?>();
    lookups.add(lookup);
    return lookup.future;
  }
}

class _FakeOpenSavedMessagesRoomUseCase extends Fake
    implements OpenSavedMessagesRoomUseCase {
  final opens = <Completer<String>>[];
  final names = <String>[];

  @override
  Future<String> execute({required String name}) {
    names.add(name);
    final open = Completer<String>();
    opens.add(open);
    return open.future;
  }
}

void main() {
  const contact = '@alice:server';

  late _FakeDirectChatRepository repository;
  late ProviderContainer container;
  late List<NewPrivateChatState> states;

  setUp(() {
    repository = _FakeDirectChatRepository();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [directChatRepositoryProvider.overrideWithValue(repository)],
    );
    states = [];
    container.listen(
      newPrivateChatControllerProvider,
      (_, next) => states.add(next),
    );
  });

  NewPrivateChatController controller() =>
      container.read(newPrivateChatControllerProvider.notifier);

  test('build_always_startsIdle', () {
    // Assert
    expect(
      container.read(newPrivateChatControllerProvider),
      const NewPrivateChatState.idle(),
    );
  });

  test('openContact_withExistingDirectChat_opensTheRoom', () async {
    // Arrange
    repository.rooms[contact] = '!dm:server';

    // Act
    await controller().openContact(matrixId: contact, displayName: 'Alice');

    // Assert
    expect(states, const [
      NewPrivateChatState.opening(),
      NewPrivateChatState.room('!dm:server'),
    ]);
  });

  test('openContact_withoutDirectChat_opensADraft', () async {
    // Act
    await controller().openContact(matrixId: contact, displayName: 'Alice');

    // Assert
    expect(
      states.last,
      const NewPrivateChatState.draft(matrixId: contact, displayName: 'Alice'),
    );
  });

  test('openContact_twiceOnTheSameRoom_notifiesTwice', () async {
    // Arrange
    repository.rooms[contact] = '!dm:server';

    // Act
    await controller().openContact(matrixId: contact);
    await controller().openContact(matrixId: contact);

    // Assert
    expect(states.whereType<NewPrivateChatRoom>(), hasLength(2));
  });

  test('openContact_whenTheInviteBackCannotBeSent_fails', () async {
    // Arrange
    const error = InviteBackFailedException('offline');
    repository.error = error;

    // Act
    await controller().openContact(matrixId: contact);

    // Assert
    expect(states, const [
      NewPrivateChatState.opening(),
      NewPrivateChatState.failed(error),
    ]);
  });

  test('openContact_whenTheLookupFails_backToIdle', () async {
    // Arrange
    repository.error = StateError('No active Matrix client');

    // Act + Assert
    await expectLater(
      controller().openContact(matrixId: contact),
      throwsStateError,
    );

    expect(
      container.read(newPrivateChatControllerProvider),
      const NewPrivateChatState.idle(),
    );
  });

  group('with a pending lookup', () {
    late _PendingFindDirectChatUseCase useCase;
    late ProviderContainer pendingContainer;

    setUp(() {
      useCase = _PendingFindDirectChatUseCase();
      pendingContainer = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [findDirectChatUseCaseProvider.overrideWithValue(useCase)],
      );
    });

    test('openContact_whileAlreadyOpening_runsASingleLookup', () async {
      // Arrange
      final pendingStates = <NewPrivateChatState>[];
      pendingContainer.listen(
        newPrivateChatControllerProvider,
        (_, next) => pendingStates.add(next),
      );
      final notifier = pendingContainer.read(
        newPrivateChatControllerProvider.notifier,
      );

      // Act
      final first = notifier.openContact(matrixId: contact);
      final second = notifier.openContact(matrixId: '@bob:server');
      useCase.lookups.single.complete('!dm:server');
      await Future.wait([first, second]);

      // Assert
      expect(useCase.lookups, hasLength(1));
      expect(pendingStates, const [
        NewPrivateChatState.opening(),
        NewPrivateChatState.room('!dm:server'),
      ]);
    });

    test('openContact_disposedDuringTheLookup_leavesTheStateAlone', () async {
      // Arrange
      final pendingStates = <NewPrivateChatState>[];
      final subscription = pendingContainer.listen(
        newPrivateChatControllerProvider,
        (_, next) => pendingStates.add(next),
      );
      final opening = pendingContainer
          .read(newPrivateChatControllerProvider.notifier)
          .openContact(matrixId: contact);
      subscription.close();
      await pendingContainer.pump();
      expect(
        pendingContainer.exists(newPrivateChatControllerProvider),
        isFalse,
      );

      // Act
      useCase.lookups.single.complete('!dm:server');
      await opening;

      // Assert
      expect(pendingStates, const [NewPrivateChatState.opening()]);
    });
  });

  group('openSavedMessages', () {
    late _FakeOpenSavedMessagesRoomUseCase useCase;
    late ProviderContainer savedContainer;
    late List<NewPrivateChatState> savedStates;

    setUp(() {
      useCase = _FakeOpenSavedMessagesRoomUseCase();
      savedContainer = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          openSavedMessagesRoomUseCaseProvider.overrideWithValue(useCase),
        ],
      );
      savedStates = [];
      savedContainer.listen(
        newPrivateChatControllerProvider,
        (_, next) => savedStates.add(next),
      );
    });

    NewPrivateChatController savedController() =>
        savedContainer.read(newPrivateChatControllerProvider.notifier);

    test('openSavedMessages_whenOpened_opensTheRoom', () async {
      // Act
      final opening = savedController().openSavedMessages(name: 'Saved');
      useCase.opens.single.complete('!saved:server');
      await opening;

      // Assert
      expect(useCase.names, ['Saved']);
      expect(savedStates, const [
        NewPrivateChatState.openingSavedMessages(),
        NewPrivateChatState.room('!saved:server'),
      ]);
    });

    test('openSavedMessages_whenItFails_reportsTheFailure', () async {
      // Act
      final opening = savedController().openSavedMessages(name: 'Saved');
      useCase.opens.single.completeError(
        SavedMessagesRoomFailedException(Exception('offline')),
      );
      await opening;

      // Assert
      expect(savedStates.last, const NewPrivateChatState.savedMessagesFailed());
    });

    test('openSavedMessages_whileOpening_runsOnce', () async {
      // Act
      final first = savedController().openSavedMessages(name: 'Saved');
      final second = savedController().openSavedMessages(name: 'Saved');
      final contactLookup = savedController().openContact(matrixId: contact);
      useCase.opens.single.complete('!saved:server');
      await Future.wait([first, second, contactLookup]);

      // Assert
      expect(useCase.opens, hasLength(1));
      expect(savedStates.last, const NewPrivateChatState.room('!saved:server'));
    });
    test('openSavedMessages_whenAnErrorEscapes_leavesTheBusyState', () async {
      // Act
      final opening = savedController().openSavedMessages(name: 'Saved');
      useCase.opens.single.completeError(StateError('boom'));

      // Assert
      await expectLater(opening, throwsStateError);
      expect(savedStates.last, const NewPrivateChatState.savedMessagesFailed());
    });
  });
}
