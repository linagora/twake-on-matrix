import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/pages/saved_messages/open_saved_messages_controller.dart';
import 'package:twake_chat/pages/saved_messages/open_saved_messages_state.dart';

import '../../providers/fake_active_account.dart';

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

class _FakeClient extends Fake implements Client {
  _FakeClient(this.userID);

  @override
  final String? userID;
}

void main() {
  late _FakeOpenSavedMessagesRoomUseCase useCase;
  late ProviderContainer container;
  late List<OpenSavedMessagesState> states;

  setUp(() {
    useCase = _FakeOpenSavedMessagesRoomUseCase();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        openSavedMessagesRoomUseCaseProvider.overrideWithValue(useCase),
        ...activeAccountOverridesFollowing(),
      ],
    );
    states = [];
    container.listen(
      openSavedMessagesControllerProvider(OpenSavedMessagesFrom.chatList),
      (_, next) => states.add(next),
    );
  });

  OpenSavedMessagesController controller() => container.read(
    openSavedMessagesControllerProvider(
      OpenSavedMessagesFrom.chatList,
    ).notifier,
  );

  test('open_whenOpened_opensTheRoom', () async {
    // Act
    final opening = controller().open(name: 'Saved');
    useCase.opens.single.complete('!saved:server');
    await opening;

    // Assert
    expect(useCase.names, ['Saved']);
    expect(states, const [
      OpenSavedMessagesState.opening(),
      OpenSavedMessagesState.opened('!saved:server'),
    ]);
  });

  test('open_whenItFails_reportsTheFailure', () async {
    // Act
    final opening = controller().open(name: 'Saved');
    useCase.opens.single.completeError(
      SavedMessagesRoomFailedException(Exception('offline')),
    );
    await opening;

    // Assert
    expect(states.last, const OpenSavedMessagesState.failed());
  });

  test('open_whileOpening_runsOnce', () async {
    // Act
    final first = controller().open(name: 'Saved');
    final second = controller().open(name: 'Saved');
    useCase.opens.single.complete('!saved:server');
    await Future.wait([first, second]);

    // Assert
    expect(useCase.opens, hasLength(1));
    expect(states.last, const OpenSavedMessagesState.opened('!saved:server'));
  });

  test('open_whenAnErrorEscapes_leavesTheOpeningState', () async {
    // Act
    final opening = controller().open(name: 'Saved');
    useCase.opens.single.completeError(StateError('boom'));

    // Assert
    await expectLater(opening, throwsStateError);
    expect(states.last, const OpenSavedMessagesState.failed());
  });

  test('open_afterAnOpen_opensAgain', () async {
    // Arrange
    final first = controller().open(name: 'Saved');
    useCase.opens.single.complete('!saved:server');
    await first;

    // Act
    final second = controller().open(name: 'Saved');
    useCase.opens.last.complete('!saved:server');
    await second;

    // Assert
    expect(useCase.opens, hasLength(2));
  });

  test('open_whenTheAccountChangesMeanwhile_doesNotOpenTheRoom', () async {
    // Arrange
    final account = container.read(fakeActiveAccountProvider.notifier)
      ..set(_FakeClient('@alice:server'));

    // Act
    final opening = controller().open(name: 'Saved');
    account.set(_FakeClient('@bob:server'));
    useCase.opens.single.complete('!saved:server');
    await opening;

    // Assert
    expect(states.last, const OpenSavedMessagesState.idle());
  });
}
