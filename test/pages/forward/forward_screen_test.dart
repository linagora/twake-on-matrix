import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/repository/forward/forward_repository.provider.dart';
import 'package:twake_chat/domain/repository/forward/forward_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/pages/forward/forward.dart';
import 'package:twake_chat/pages/forward/forward_saved_messages_tile.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/searchable_app_bar.dart';

import '../../providers/fake_active_account.dart';
import 'forward_screen_test.mocks.dart';

class _FakeOpenSavedMessagesRoomUseCase extends Fake
    implements OpenSavedMessagesRoomUseCase {
  @override
  Future<String> execute({required String name}) async => '!saved:example.com';
}

@GenerateNiceMocks([
  MockSpec<ForwardRepository>(),
  MockSpec<Client>(),
  MockSpec<Room>(),
])
void main() {
  const message = {'msgtype': 'm.text', 'body': 'hello'};
  const copy = {...message, 'app.twake.chat.forwarded': <String, Object?>{}};
  const roomIds = ['!a:example.com', '!b:example.com'];

  late MockForwardRepository mockRepository;

  // The shared app bar still reads ResponsiveUtils from GetIt.
  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDownAll(() => GetIt.instance.reset());

  setUp(() {
    mockRepository = MockForwardRepository();
    when(mockRepository.isJoined(any)).thenReturn(true);
  });

  Future<L10n> pumpForwardScreen(
    WidgetTester tester, {
    List<Map<String, Object?>> messages = const [message],
    Client? client,
    Stream<String?>? savedMessagesRoomId,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          forwardRepositoryProvider.overrideWithValue(mockRepository),
          openSavedMessagesRoomUseCaseProvider.overrideWithValue(
            _FakeOpenSavedMessagesRoomUseCase(),
          ),
          if (savedMessagesRoomId != null)
            savedMessagesRoomIdProvider.overrideWith(
              (ref) => savedMessagesRoomId,
            ),
          ...activeAccountOverrides(client),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Forward(messages: messages),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return L10n.of(tester.element(find.byType(Forward)))!;
  }

  ForwardScreenState screen(WidgetTester tester) =>
      tester.state<ForwardScreenState>(find.byType(Forward));

  bool isBackButtonShown(WidgetTester tester) => tester
      .widget<SearchableAppBar>(find.byType(SearchableAppBar))
      .displayBackButton;

  void selectRooms(WidgetTester tester) {
    for (final roomId in roomIds) {
      screen(tester).onToggleSelectChat(roomId);
    }
  }

  void answerSends(Future<void> Function() answer) => when(
    mockRepository.sendMessage(
      roomId: anyNamed('roomId'),
      content: anyNamed('content'),
    ),
  ).thenAnswer((_) async => answer());

  Future<void> settleSend(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  MockRoom notesRoom(Client client, String id) {
    final room = MockRoom();
    when(room.id).thenReturn(id);
    when(room.client).thenReturn(client);
    when(room.membership).thenReturn(Membership.join);
    when(room.getLocalizedDisplayname(any)).thenReturn('Notes $id');
    when(room.getState(EventTypes.RoomCreate)).thenReturn(
      Event(
        content: {'type': NotesRoomExtension.type},
        type: EventTypes.RoomCreate,
        eventId: '\$create',
        senderId: '@me:example.com',
        originServerTs: DateTime(2026),
        stateKey: '',
        room: room,
      ),
    );
    return room;
  }

  testWidgets('forward_whenNothingIsSent_keepsTheScreenOpenAndHidesTheDialog', (
    tester,
  ) async {
    // Arrange
    final l10n = await pumpForwardScreen(tester);
    final sent = Completer<void>();
    answerSends(() => sent.future);
    selectRooms(tester);

    // Act
    screen(tester).forwardAction();
    await tester.pump(const Duration(milliseconds: 800));
    final dialogsWhileSending = find.byType(ProgressDialog).evaluate().length;
    final backButtonWhileSending = isBackButtonShown(tester);
    sent.completeError(Exception('network'));
    await settleSend(tester);

    // Assert
    expect(dialogsWhileSending, 1);
    expect(backButtonWhileSending, isFalse);
    expect(find.byType(ProgressDialog), findsNothing);
    expect(find.byType(Forward), findsOneWidget);
    expect(find.text(l10n.forwardFailed), findsOneWidget);
    expect(isBackButtonShown(tester), isTrue);
    expect(screen(tester).selectedRoomIds, roomIds);
  });

  testWidgets('forward_retryAfterFailure_closesTheScreenWithTheSummary', (
    tester,
  ) async {
    // Arrange
    final l10n = await pumpForwardScreen(tester);
    answerSends(() => Future.error(Exception('network')));
    selectRooms(tester);
    screen(tester).forwardAction();
    await settleSend(tester);
    answerSends(() async {});

    // Act
    screen(tester).forwardAction();
    await settleSend(tester);

    // Assert
    expect(find.byType(ProgressDialog), findsNothing);
    expect(find.byType(Forward), findsNothing);
    expect(find.text(l10n.forwardedToChats(2)), findsOneWidget);
  });

  testWidgets('forward_whenOnlySomeRoomsSucceed_closesTheScreen', (
    tester,
  ) async {
    // Arrange
    final l10n = await pumpForwardScreen(tester);
    when(
      mockRepository.sendMessage(roomId: roomIds.last, content: copy),
    ).thenAnswer((_) => Future.error(Exception('network')));
    selectRooms(tester);

    // Act
    screen(tester).forwardAction();
    await settleSend(tester);

    // Assert
    expect(find.byType(Forward), findsNothing);
    expect(
      find.text(l10n.forwardedToChatsPartial(1, roomIds.length)),
      findsOneWidget,
    );
  });

  testWidgets(
    'forward_whenEveryRoomGotOnlySomeMessages_closesWithThePartialSummary',
    (tester) async {
      // Arrange
      const second = {'msgtype': 'm.text', 'body': 'second'};
      const secondCopy = {
        ...second,
        'app.twake.chat.forwarded': <String, Object?>{},
      };
      final l10n = await pumpForwardScreen(tester, messages: [message, second]);
      when(
        mockRepository.sendMessage(
          roomId: anyNamed('roomId'),
          content: secondCopy,
        ),
      ).thenAnswer((_) => Future.error(Exception('network')));
      selectRooms(tester);

      // Act
      screen(tester).forwardAction();
      await settleSend(tester);

      // Assert
      expect(find.byType(Forward), findsNothing);
      expect(find.text(l10n.forwardFailed), findsNothing);
      expect(
        find.text(l10n.forwardedToChatsPartial(0, roomIds.length)),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'forward_whenTheOnlyRoomGotSomeMessages_closesWithThePartialSummary',
    (tester) async {
      // Arrange
      const second = {'msgtype': 'm.text', 'body': 'second'};
      const secondCopy = {
        ...second,
        'app.twake.chat.forwarded': <String, Object?>{},
      };
      final l10n = await pumpForwardScreen(tester, messages: [message, second]);
      when(
        mockRepository.sendMessage(roomId: roomIds.first, content: secondCopy),
      ).thenAnswer((_) => Future.error(Exception('network')));
      screen(tester).onToggleSelectChat(roomIds.first);

      // Act
      screen(tester).forwardAction();
      await settleSend(tester);

      // Assert
      expect(find.byType(Forward), findsNothing);
      expect(find.text(l10n.forwardedToChatsPartial(0, 1)), findsOneWidget);
    },
  );

  testWidgets('forward_whenTheUseCaseThrowsAnError_hidesTheDialogAndStays', (
    tester,
  ) async {
    // Arrange
    final l10n = await pumpForwardScreen(tester);
    when(mockRepository.isJoined(any)).thenThrow(StateError('bug'));
    selectRooms(tester);
    final errors = <Object>[];

    // Act
    runZonedGuarded(
      screen(tester).forwardAction,
      (error, _) => errors.add(error),
    );
    await settleSend(tester);
    final snackBarShown = find.text(l10n.forwardFailed).evaluate().isNotEmpty;
    when(mockRepository.isJoined(any)).thenReturn(true);
    screen(tester).forwardAction();
    await settleSend(tester);

    // Assert
    expect(errors.single, isStateError);
    expect(snackBarShown, isTrue);
    expect(find.byType(ProgressDialog), findsNothing);
    expect(find.byType(Forward), findsNothing);
    expect(find.text(l10n.forwardedToChats(2)), findsOneWidget);
  });

  testWidgets('savedMessages_whenSelected_offersToSend', (tester) async {
    // Arrange
    final l10n = await pumpForwardScreen(tester);
    final sendButtonBefore = find.byTooltip(l10n.send).evaluate().length;

    // Act
    await tester.tap(find.text(l10n.savedMessagesRoom));
    await tester.pump();

    // Assert
    expect(sendButtonBefore, 0);
    expect(find.byTooltip(l10n.send), findsOneWidget);
  });

  testWidgets('savedMessages_whenTheSearchDoesNotMatch_isHidden', (
    tester,
  ) async {
    // Arrange
    await pumpForwardScreen(tester);

    // Act
    screen(tester).searchTextEditingController.text = 'alice';
    await tester.pump();

    // Assert
    expect(find.byType(ForwardSavedMessagesTile), findsNothing);
  });

  testWidgets('forward_toSavedMessages_sendsToTheSavedMessagesRoom', (
    tester,
  ) async {
    // Arrange
    final l10n = await pumpForwardScreen(tester);
    answerSends(() async {});
    selectRooms(tester);
    await tester.tap(find.text(l10n.savedMessagesRoom));
    await tester.pump();

    // Act
    screen(tester).forwardAction();
    await settleSend(tester);

    // Assert
    verify(
      mockRepository.sendMessage(roomId: '!saved:example.com', content: copy),
    ).called(1);
  });

  testWidgets(
    'savedMessages_whenASelectedRoomBecomesSavedMessages_movesItsSelection',
    (tester) async {
      // Arrange
      const notesRoomId = '!notes:example.com';
      final client = MockClient();
      final rooms = [notesRoom(client, notesRoomId)];
      when(client.rooms).thenReturn(rooms);
      final savedRoomId = StreamController<String?>();
      addTearDown(savedRoomId.close);
      await pumpForwardScreen(
        tester,
        client: client,
        savedMessagesRoomId: savedRoomId.stream,
      );
      screen(tester).onToggleSelectChat(notesRoomId);

      // Act
      savedRoomId.add(notesRoomId);
      await tester.pumpAndSettle();

      // Assert
      expect(screen(tester).selectedRoomIds, isEmpty);
      expect(screen(tester).isSavedMessagesSelectedNotifier.value, isTrue);
      expect(find.text('Notes $notesRoomId'), findsNothing);
    },
  );

  testWidgets(
    'savedMessages_whenSavedMessagesMovesToAnotherSelectedRoom_keepsTheFirst',
    (tester) async {
      // Arrange
      const first = '!first:example.com';
      const second = '!second:example.com';
      final client = MockClient();
      final rooms = [notesRoom(client, first), notesRoom(client, second)];
      when(client.rooms).thenReturn(rooms);
      final savedRoomId = StreamController<String?>();
      addTearDown(savedRoomId.close);
      await pumpForwardScreen(
        tester,
        client: client,
        savedMessagesRoomId: savedRoomId.stream,
      );
      screen(tester).onToggleSelectChat(first);
      screen(tester).onToggleSelectChat(second);

      // Act
      savedRoomId.add(first);
      await tester.pumpAndSettle();
      savedRoomId.add(second);
      await tester.pumpAndSettle();

      // Assert
      expect(screen(tester).selectedRoomIds, [first]);
      expect(screen(tester).isSavedMessagesSelectedNotifier.value, isTrue);
    },
  );

  testWidgets(
    'savedMessages_whenSavedMessagesMovesToAnUnselectedRoom_unticksIt',
    (tester) async {
      // Arrange
      const first = '!first:example.com';
      const second = '!second:example.com';
      final client = MockClient();
      final rooms = [notesRoom(client, first), notesRoom(client, second)];
      when(client.rooms).thenReturn(rooms);
      final savedRoomId = StreamController<String?>();
      addTearDown(savedRoomId.close);
      await pumpForwardScreen(
        tester,
        client: client,
        savedMessagesRoomId: savedRoomId.stream,
      );
      screen(tester).onToggleSelectChat(first);

      // Act
      savedRoomId.add(first);
      await tester.pumpAndSettle();
      savedRoomId.add(second);
      await tester.pumpAndSettle();

      // Assert
      expect(screen(tester).selectedRoomIds, [first]);
      expect(screen(tester).isSavedMessagesSelectedNotifier.value, isFalse);
    },
  );

  testWidgets(
    'savedMessages_whenPickedBeforeTheMove_staysTickedAfterTheRoomGoesBack',
    (tester) async {
      // Arrange
      const first = '!first:example.com';
      const second = '!second:example.com';
      final client = MockClient();
      final rooms = [notesRoom(client, first), notesRoom(client, second)];
      when(client.rooms).thenReturn(rooms);
      final savedRoomId = StreamController<String?>();
      addTearDown(savedRoomId.close);
      await pumpForwardScreen(
        tester,
        client: client,
        savedMessagesRoomId: savedRoomId.stream,
      );
      screen(tester).onToggleSavedMessages();
      screen(tester).onToggleSelectChat(first);

      // Act
      savedRoomId.add(first);
      await tester.pumpAndSettle();
      savedRoomId.add(second);
      await tester.pumpAndSettle();

      // Assert
      expect(screen(tester).selectedRoomIds, [first]);
      expect(screen(tester).isSavedMessagesSelectedNotifier.value, isTrue);
    },
  );

  testWidgets(
    'savedMessages_whenUntickedDuringTheMove_staysUntickedAfterTheRoomGoesBack',
    (tester) async {
      // Arrange
      const first = '!first:example.com';
      const second = '!second:example.com';
      final client = MockClient();
      final rooms = [notesRoom(client, first), notesRoom(client, second)];
      when(client.rooms).thenReturn(rooms);
      final savedRoomId = StreamController<String?>();
      addTearDown(savedRoomId.close);
      await pumpForwardScreen(
        tester,
        client: client,
        savedMessagesRoomId: savedRoomId.stream,
      );
      screen(tester).onToggleSelectChat(first);
      savedRoomId.add(first);
      await tester.pumpAndSettle();

      // Act
      screen(tester).onToggleSavedMessages();
      savedRoomId.add(second);
      await tester.pumpAndSettle();

      // Assert
      expect(screen(tester).selectedRoomIds, isEmpty);
      expect(screen(tester).isSavedMessagesSelectedNotifier.value, isFalse);
    },
  );
}
