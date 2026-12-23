import 'dart:async';

import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Consumer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/meeting/repositories/room_meetings_repository_impl.provider.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/exceptions/room_meetings_exception.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';
import 'package:twake_chat/domain/usecase/room/ban_user_interactor.dart';
import 'package:twake_chat/domain/usecase/room/timeline_search_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/block_user_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/domain/usecase/user_info/get_user_info_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/providers/room_meetings_provider.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../chat_details_room_members_listener_test.mocks.dart';
import '../fake_room_members_repository.dart';

const _roomId = '!group:example.com';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

class _FakeUserInfoInteractor extends Fake implements GetUserInfoInteractor {
  @override
  Stream<Either<Failure, Success>> execute({String? userId}) =>
      Stream.value(const Left(NoUserIdFailure()));
}

class _FakeBlockUserInteractor extends Fake implements BlockUserInteractor {}

class _FakeUnblockUserInteractor extends Fake
    implements UnblockUserInteractor {}

class _ControlledRepository implements RoomMeetingsRepository {
  final meetings = StreamController<List<RoomMeeting>>();

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) => meetings.stream;
}

Client _client() {
  final client = MockClient();
  final room = MockRoom();
  when(client.getRoomById(_roomId)).thenReturn(room);
  when(client.onEvent).thenReturn(CachedStreamController());
  when(client.onSync).thenReturn(CachedStreamController());
  when(client.ignoredUsers).thenReturn([]);
  when(room.id).thenReturn(_roomId);
  when(room.client).thenReturn(client);
  when(room.onUpdate).thenReturn(CachedStreamController());
  when(room.isSpace).thenReturn(false);
  when(
    room.unsafeGetUserFromMemoryOrFallback(any),
  ).thenReturn(User('@bob:example.com', room: room));
  when(room.ownPowerLevel).thenReturn(PowerLevel(100));
  when(room.getParticipants()).thenReturn([]);
  when(room.getParticipants(any)).thenAnswer((_) => []);
  when(room.summary).thenReturn(RoomSummary.fromJson({}));
  when(room.getLocalizedDisplayname(any)).thenReturn('Group');
  when(room.getTimeline()).thenAnswer((_) async => MockTimeline());
  return client;
}

Future<void> _pumpDetails(
  WidgetTester tester,
  _ControlledRepository repository, {
  bool waitForMeetings = false,
  Widget screen = const ChatDetails(roomId: _roomId, isInStack: true),
}) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = _client();
  final router = GoRouter(
    navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
    initialLocation: '/details',
    routes: [
      GoRoute(
        path: '/details',
        builder: (_, _) => Scaffold(
          body: Consumer(
            builder: (_, ref, _) {
              final meetings = ref.watch(roomMeetingsProvider(_roomId));
              if (waitForMeetings && meetings.value == null) {
                return const SizedBox();
              }
              return screen;
            },
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(repository.meetings.close);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        matrixClientProvider.overrideWithValue(client),
        activeUserIdProvider.overrideWithValue('@me:example.com'),
        roomMembersRepositoryProvider.overrideWithValue(
          FakeRoomMembersRepository(),
        ),
        roomMeetingsRepositoryProvider.overrideWithValue(repository),
      ],
      child: Provider<MatrixState>.value(
        value: _FakeMatrixState(client),
        child: Builder(
          builder: (context) => MaterialApp.router(
            routerConfig: router,
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            theme: TwakeThemes.buildTheme(context, Brightness.light, null),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpDirectChat(
  WidgetTester tester,
  _ControlledRepository repository,
) {
  GetIt.instance
    ..registerSingleton<GetUserInfoInteractor>(_FakeUserInfoInteractor())
    ..registerSingleton<BlockUserInteractor>(_FakeBlockUserInteractor())
    ..registerSingleton<UnblockUserInteractor>(_FakeUnblockUserInteractor());
  return _pumpDetails(
    tester,
    repository,
    screen: const ChatProfileInfo(
      roomId: _roomId,
      isInStack: true,
      isDraftInfo: false,
      onBack: null,
      onSearch: null,
    ),
  );
}

Future<void> _emit(
  WidgetTester tester,
  _ControlledRepository repository,
  List<RoomMeeting> meetings,
) async {
  repository.meetings.add(meetings);
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Future<void> _openMeetings(WidgetTester tester) => _openTab(tester, 'Meetings');

String? _selectedTab(WidgetTester tester) {
  final bar = tester.widget<TabBar>(find.byType(TabBar));
  final tab = bar.tabs[bar.controller!.index] as Tab;
  return (tab.child! as Text).data;
}

final _upcoming = RoomMeeting(
  id: 'a',
  meeting: Meeting(
    title: 'Roadmap',
    start: DateTime.utc(2099, 1, 5, 9),
    end: DateTime.utc(2099, 1, 5, 10),
    isAllDay: false,
  ),
);

void main() {
  late _ControlledRepository repository;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    GetIt.instance
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<BanUserInteractor>(MockBanUserInteractor())
      ..registerSingleton<TimelineSearchEventInteractor>(
        MockTimelineSearchEventInteractor(),
      );
    repository = _ControlledRepository();
  });

  tearDown(() {
    GetIt.instance.reset();
    PlatformInfos.isTestingForIOS = false;
  });

  testWidgets('a room without upcoming meeting has no Meetings tab', (
    tester,
  ) async {
    await _pumpDetails(tester, repository);
    await _emit(tester, repository, const []);

    expect(find.text('Meetings'), findsNothing);
  });

  testWidgets('a room with an upcoming meeting shows the Meetings tab', (
    tester,
  ) async {
    await _pumpDetails(tester, repository);
    await _emit(tester, repository, [_upcoming]);

    expect(find.text('Meetings'), findsOneWidget);

    await _openMeetings(tester);

    expect(find.text('Roadmap'), findsOneWidget);
  });

  testWidgets('shows the Meetings tab for meetings already loaded', (
    tester,
  ) async {
    repository.meetings.add([_upcoming]);
    await _pumpDetails(tester, repository, waitForMeetings: true);

    expect(find.text('Meetings'), findsOneWidget);
  });

  testWidgets('a direct chat without upcoming meeting has no Meetings tab', (
    tester,
  ) async {
    await _pumpDirectChat(tester, repository);
    await _emit(tester, repository, const []);

    expect(find.text('Meetings'), findsNothing);
  });

  testWidgets('a direct chat shows its meetings in the Meetings tab', (
    tester,
  ) async {
    await _pumpDirectChat(tester, repository);
    await _emit(tester, repository, [_upcoming]);

    expect(find.text('Meetings'), findsOneWidget);

    await _openMeetings(tester);

    expect(find.text('Roadmap'), findsOneWidget);
  });

  testWidgets('the Meetings tab goes away when no meeting is left', (
    tester,
  ) async {
    await _pumpDetails(tester, repository);
    await _emit(tester, repository, [_upcoming]);
    await _openMeetings(tester);

    await _emit(tester, repository, const []);

    expect(find.text('Meetings'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a room whose meetings cannot be read has no Meetings tab', (
    tester,
  ) async {
    await _pumpDetails(tester, repository);

    repository.meetings.addError(
      RoomMeetingsReadException(Exception('unreadable')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Meetings'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the meetings shown when a later read fails', (
    tester,
  ) async {
    await _pumpDetails(tester, repository);
    await _emit(tester, repository, [_upcoming]);
    await _openMeetings(tester);

    repository.meetings.addError(
      RoomMeetingsReadException(Exception('unreadable')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Meetings'), findsOneWidget);
    expect(find.text('Roadmap'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keeps the tab the user is on while the Meetings tab comes and goes',
    (tester) async {
      await _pumpDetails(tester, repository);
      await _openTab(tester, 'Files');

      await _emit(tester, repository, [_upcoming]);
      expect(_selectedTab(tester), 'Files');

      await _emit(tester, repository, const []);
      expect(_selectedTab(tester), 'Files');
    },
  );
}
