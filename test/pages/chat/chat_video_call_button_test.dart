import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/domain/model/rtc_focus.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/domain/video_call/usecases/start_video_call_usecase.dart';
import 'package:twake_chat/domain/video_call/usecases/start_video_call_usecase.provider.dart';
import 'package:twake_chat/domain/exception/video_call/video_call_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_video_call_button.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

import '../../domain/call/fake_call_repository.dart';
import 'chat_video_call_button_test.mocks.dart';

class _FakeChatController extends Fake implements ChatController {
  _FakeChatController(this.room);

  @override
  final Room? room;

  @override
  bool canStartVideoCall(String? videoCallBaseUrl) => videoCallBaseUrl != null;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeChatController';
}

@GenerateNiceMocks([
  MockSpec<StartVideoCallUseCase>(),
  MockSpec<Client>(),
  MockSpec<Room>(),
])
void main() {
  late MockStartVideoCallUseCase mockUseCase;
  late MockClient mockClient;
  late MockRoom mockRoom;
  late FakeCallRepository repository;

  const testRoomId = '!room:example.com';

  HomeserverSummary summaryOf({
    required bool withVideoCall,
    bool withTokenService = false,
  }) => HomeserverSummary(
    discoveryInformation: DiscoveryInformation(
      mHomeserver: HomeserverInformation(
        baseUrl: Uri.parse('https://matrix.example.com'),
      ),
      additionalProperties: {
        if (withVideoCall)
          RtcFocus.rtcFociKey: [
            {
              'type': RtcFocus.liveKitType,
              'livekit_base_url': 'https://meet.example.com/',
              if (withTokenService)
                'livekit_service_url': 'https://rtc.example.com',
            },
          ],
      },
    ),
    versions: GetVersionsResponse(versions: ['v1.11']),
    loginFlows: [],
  );

  PostExpectation<Future<void>> whenExecute() => when(
    mockUseCase.execute(
      roomId: anyNamed('roomId'),
      baseUrl: anyNamed('baseUrl'),
      startedTitle: anyNamed('startedTitle'),
    ),
  );

  Future<void> pumpTree(
    WidgetTester tester,
    ProviderContainer container, {
    bool showButton = true,
    Room? room,
  }) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: showButton
              ? ChatVideoCallButton(_FakeChatController(room ?? mockRoom))
              : const SizedBox.shrink(),
        ),
      ),
    ),
  );

  Future<ProviderContainer> pumpButton(
    WidgetTester tester, {
    bool withVideoCall = true,
    bool withTokenService = false,
    String? savedMessagesRoomId,
  }) async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        savedMessagesRoomIdProvider.overrideWith(
          (ref) => Stream.value(savedMessagesRoomId),
        ),
        startVideoCallUseCaseProvider(
          mockClient,
        ).overrideWithValue(mockUseCase),
        callRepositoryProvider.overrideWithValue(repository),
        activeMatrixClientProvider.overrideWithValue(null),
      ],
    );
    container
        .read(loginHomeserverSummaryProvider.notifier)
        .set(
          summaryOf(
            withVideoCall: withVideoCall,
            withTokenService: withTokenService,
          ),
        );

    await pumpTree(tester, container);
    return container;
  }

  Future<void> startTheCall(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('call-start')));
    for (var i = 0; i < 2; i++) {
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  }

  setUp(() {
    GetIt.instance.registerSingleton(ResponsiveUtils());
    mockUseCase = MockStartVideoCallUseCase();
    repository = FakeCallRepository();
    mockClient = MockClient();
    mockRoom = MockRoom();
    when(mockRoom.client).thenReturn(mockClient);
    when(mockClient.userID).thenReturn('@alice:example.com');
    when(mockRoom.id).thenReturn(testRoomId);
    when(mockRoom.canChangeStateEvent(any)).thenReturn(true);
  });

  tearDown(() => GetIt.instance.reset());

  group('ChatVideoCallButton', () {
    void markAsNotesRoom() =>
        when(mockRoom.getState(EventTypes.RoomCreate)).thenReturn(
          Event(
            content: {'type': NotesRoomExtension.type},
            type: EventTypes.RoomCreate,
            eventId: '\$create',
            senderId: '@alice:example.com',
            originServerTs: DateTime(2026),
            stateKey: '',
            room: mockRoom,
          ),
        );

    testWidgets('build_inSavedMessages_isHidden', (tester) async {
      // Arrange
      markAsNotesRoom();

      // Act
      await pumpButton(
        tester,
        withTokenService: true,
        savedMessagesRoomId: testRoomId,
      );
      await tester.pump();

      // Assert
      expect(find.byTooltip('Start call'), findsNothing);
    });

    testWidgets('build_inAStoredRoomOfAnotherType_offersTheCall', (
      tester,
    ) async {
      // Act
      await pumpButton(
        tester,
        withTokenService: true,
        savedMessagesRoomId: testRoomId,
      );
      await tester.pump();

      // Assert
      expect(find.byTooltip('Start call'), findsOneWidget);
    });

    testWidgets('build_whenHomeserverHasNoVideoCall_isHidden', (tester) async {
      // Act
      await pumpButton(tester, withVideoCall: false);

      // Assert
      expect(find.byType(TwakeIconButton), findsNothing);
    });

    testWidgets('build_whenTheClientHasNoUserId_isHidden', (tester) async {
      // Arrange
      when(mockClient.userID).thenReturn(null);

      // Act
      await pumpButton(tester);

      // Assert
      expect(find.byType(TwakeIconButton), findsNothing);
      final child = tester.widget<SizedBox>(
        find.descendant(
          of: find.byType(ChatVideoCallButton),
          matching: find.byType(SizedBox),
        ),
      );
      expect((child.width, child.height), (0.0, 0.0));
    });

    testWidgets('onTap_withATokenService_opensTheInAppCall', (tester) async {
      // Arrange
      when(mockRoom.getLocalizedDisplayname()).thenReturn('Team');
      await pumpButton(tester, withTokenService: true);

      // Act
      await tester.tap(find.byTooltip('Start call'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(CallScreen), findsOneWidget);
      verifyNever(
        mockUseCase.execute(
          roomId: anyNamed('roomId'),
          baseUrl: anyNamed('baseUrl'),
          startedTitle: anyNamed('startedTitle'),
        ),
      );
    });

    testWidgets('onTap_withATokenService_opensACallThatRings', (tester) async {
      when(mockRoom.getLocalizedDisplayname()).thenReturn('Team');
      await pumpButton(tester, withTokenService: true);

      await tester.tap(find.byTooltip('Start call'));
      await tester.pumpAndSettle();
      await startTheCall(tester);

      expect(repository.calls, contains(startsWith('ring $testRoomId')));
      expect(repository.calls, isNot(contains(startsWith('started'))));
    });

    testWidgets('onLongPress_startWithoutRinging_opensACallThatDoesNotRing', (
      tester,
    ) async {
      when(mockRoom.getLocalizedDisplayname()).thenReturn('Team');
      await pumpButton(tester, withTokenService: true);

      await tester.longPress(find.byType(TwakeIconButton));
      await tester.pumpAndSettle();
      expect(find.text('Start call'), findsOneWidget);
      await tester.tap(find.text('Start without ringing'));
      await tester.pumpAndSettle();
      await startTheCall(tester);

      expect(repository.calls, contains(startsWith('started $testRoomId')));
      expect(repository.calls, isNot(contains(startsWith('ring'))));
    });

    testWidgets('build_withATokenServiceInAnEncryptedRoom_offersTheCall', (
      tester,
    ) async {
      // Arrange
      when(mockRoom.encrypted).thenReturn(true);

      // Act
      await pumpButton(tester, withTokenService: true);

      // Assert
      expect(find.byTooltip('Start call'), findsOneWidget);
    });

    testWidgets(
      'onTap_withATokenServiceForAMemberWithoutTheRight_sendsTheMeetLink',
      (tester) async {
        // Arrange
        when(
          mockRoom.canChangeStateEvent(CallEventTypes.callMember),
        ).thenReturn(false);
        await pumpButton(tester, withTokenService: true);

        // Act
        await tester.tap(find.byType(TwakeIconButton));
        await tester.pump();

        // Assert
        verify(
          mockUseCase.execute(
            roomId: testRoomId,
            baseUrl: 'https://meet.example.com',
            startedTitle: 'Has started a video call',
          ),
        ).called(1);
      },
    );

    testWidgets('onTap_withoutATokenService_sendsTheMeetLink', (tester) async {
      // Arrange
      await pumpButton(tester);

      // Act
      await tester.tap(find.byType(TwakeIconButton));
      await tester.pump();

      // Assert
      verify(
        mockUseCase.execute(
          roomId: testRoomId,
          baseUrl: 'https://meet.example.com',
          startedTitle: 'Has started a video call',
        ),
      ).called(1);
    });

    testWidgets('build_whileTheCallIsStarting_showsAProgressIndicator', (
      tester,
    ) async {
      // Arrange
      final completer = Completer<void>();
      whenExecute().thenAnswer((_) => completer.future);
      await pumpButton(tester);

      // Act
      await tester.tap(find.byType(TwakeIconButton));
      await tester.pump();

      // Assert
      expect(find.byType(TwakeIconButton), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete();
      await tester.pump();
      expect(find.byType(TwakeIconButton), findsOneWidget);
    });

    testWidgets('onTap_whileTheCallIsStarting_startsASingleCall', (
      tester,
    ) async {
      // Arrange
      final completer = Completer<void>();
      whenExecute().thenAnswer((_) => completer.future);
      await pumpButton(tester);

      // Act
      await tester.tap(find.byType(TwakeIconButton));
      await tester.pump();
      await tester.tap(find.byType(CircularProgressIndicator));
      completer.complete();
      await tester.pump();

      // Assert
      verify(
        mockUseCase.execute(
          roomId: anyNamed('roomId'),
          baseUrl: anyNamed('baseUrl'),
          startedTitle: anyNamed('startedTitle'),
        ),
      ).called(1);
    });

    testWidgets('onTap_afterTheButtonIsRebuiltMidStart_startsASingleCall', (
      tester,
    ) async {
      // Arrange
      final completer = Completer<void>();
      whenExecute().thenAnswer((_) => completer.future);
      final container = await pumpButton(tester);
      await tester.tap(find.byType(TwakeIconButton));
      await tester.pump();

      // Act
      await pumpTree(tester, container, showButton: false);
      await pumpTree(tester, container);
      await tester.tap(find.byType(ChatVideoCallButton));
      await tester.pump();

      // Assert
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      completer.complete();
      await tester.pump();
      expect(find.byType(TwakeIconButton), findsOneWidget);
      verify(
        mockUseCase.execute(
          roomId: anyNamed('roomId'),
          baseUrl: anyNamed('baseUrl'),
          startedTitle: anyNamed('startedTitle'),
        ),
      ).called(1);
    });

    testWidgets('build_whenTheCallEndsWhileTheButtonIsGone_offersItAgain', (
      tester,
    ) async {
      // Arrange
      final completer = Completer<void>();
      whenExecute().thenAnswer((_) => completer.future);
      final container = await pumpButton(tester);
      await tester.tap(find.byType(TwakeIconButton));
      await tester.pump();
      await pumpTree(tester, container, showButton: false);

      // Act
      completer.completeError(
        VideoCallRoomCreationFailedException(cause: Exception('502')),
      );
      await tester.pump();
      await pumpTree(tester, container);

      // Assert
      expect(find.byType(TwakeIconButton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets(
      'build_whileTheCallIsStartingFromAnotherAccount_offersTheCall',
      (tester) async {
        // Arrange
        final completer = Completer<void>();
        whenExecute().thenAnswer((_) => completer.future);
        final container = await pumpButton(tester);
        await tester.tap(find.byType(TwakeIconButton));
        await tester.pump();
        final bobClient = MockClient();
        when(bobClient.userID).thenReturn('@bob:example.com');
        final bobRoom = MockRoom();
        when(bobRoom.client).thenReturn(bobClient);
        when(bobRoom.id).thenReturn(testRoomId);

        // Act
        await pumpTree(tester, container, room: bobRoom);

        // Assert
        expect(find.byType(TwakeIconButton), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        completer.complete();
        await tester.pump();
      },
    );

    testWidgets('build_whenTheCallFailsToStart_showsASnackBar', (tester) async {
      // Arrange
      whenExecute().thenAnswer(
        (_) => Future.error(
          VideoCallRoomCreationFailedException(cause: Exception('502')),
        ),
      );
      await pumpButton(tester);

      // Act
      await tester.tap(find.byType(TwakeIconButton));
      await tester.pump();
      await tester.pump();

      // Assert
      expect(find.text('Failed to start the call'), findsOneWidget);
      expect(find.byType(TwakeIconButton), findsOneWidget);
    });

    testWidgets('onRetry_afterTheCallFailedToStart_startsItAgain', (
      tester,
    ) async {
      // Arrange
      whenExecute().thenAnswer(
        (_) => Future.error(
          VideoCallRoomCreationFailedException(cause: Exception('502')),
        ),
      );
      await pumpButton(tester);
      await tester.tap(find.byType(TwakeIconButton));
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();

      // Assert
      verify(
        mockUseCase.execute(
          roomId: anyNamed('roomId'),
          baseUrl: anyNamed('baseUrl'),
          startedTitle: anyNamed('startedTitle'),
        ),
      ).called(2);
    });
  });
}
