import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/usecase/room/ban_user_interactor.dart';
import 'package:twake_chat/domain/usecase/room/timeline_search_event_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details.dart';
import 'package:twake_chat/pages/chat_details/room_members_controller.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import 'chat_details_room_members_listener_test.mocks.dart';
import 'fake_room_members_repository.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

const _roomId = '!group:example.com';
const _alice = '@alice:example.com';

MockRoom _group() {
  final client = MockClient();
  final room = MockRoom();
  when(client.getRoomById(_roomId)).thenReturn(room);
  when(client.onEvent).thenReturn(CachedStreamController());
  when(client.onSync).thenReturn(CachedStreamController());
  when(room.id).thenReturn(_roomId);
  when(room.client).thenReturn(client);
  when(room.onUpdate).thenReturn(CachedStreamController());
  when(room.isSpace).thenReturn(false);
  when(room.ownPowerLevel).thenReturn(PowerLevel(100));
  when(room.getParticipants()).thenReturn([]);
  when(room.getParticipants(any)).thenAnswer((_) => []);
  when(room.summary).thenReturn(RoomSummary.fromJson({}));
  when(room.getLocalizedDisplayname(any)).thenReturn('Group');
  when(room.getTimeline()).thenAnswer((_) async => MockTimeline());
  return room;
}

Future<RoomMembersController> _pumpDetails(
  WidgetTester tester,
  FakeRoomMembersRepository repository,
) async {
  final client = _group().client;
  final router = GoRouter(
    navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
    initialLocation: '/details',
    routes: [
      GoRoute(
        path: '/details',
        builder: (_, _) =>
            const Scaffold(body: ChatDetails(roomId: _roomId, isInStack: true)),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        matrixClientProvider.overrideWithValue(client),
        activeUserIdProvider.overrideWithValue('@me:example.com'),
        roomMembersRepositoryProvider.overrideWithValue(repository),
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
  return ProviderScope.containerOf(
    tester.element(find.byType(ChatDetails)),
  ).read(roomMembersControllerProvider(_roomId).notifier);
}

Future<void> _settleDialog(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 1));

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<Timeline>(),
  MockSpec<BanUserInteractor>(),
  MockSpec<TimelineSearchEventInteractor>(),
])
void main() {
  late FakeRoomMembersRepository repository;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    GetIt.instance
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<BanUserInteractor>(MockBanUserInteractor())
      ..registerSingleton<TimelineSearchEventInteractor>(
        MockTimelineSearchEventInteractor(),
      );
    repository = FakeRoomMembersRepository();
  });

  tearDown(() {
    GetIt.instance.reset();
    PlatformInfos.isTestingForIOS = false;
  });

  testWidgets('a role change shows the loading dialog, then its error', (
    tester,
  ) async {
    final controller = await _pumpDetails(tester, repository);

    final change = controller.changeRole(userId: _alice, powerLevel: 80);
    await _settleDialog(tester);
    expect(find.byType(ProgressDialog), findsOneWidget);

    repository.pending.completeError(
      const RoomMembersPermissionDeniedException(),
    );
    await change;
    await _settleDialog(tester);

    expect(find.byType(ProgressDialog), findsNothing);
    expect(
      find.text(
        L10n.of(
          tester.element(find.byType(ChatDetails)),
        )!.permissionErrorChangeRole,
      ),
      findsOneWidget,
    );
  });

  testWidgets('a server error shows a generic message, not its text', (
    tester,
  ) async {
    final controller = await _pumpDetails(tester, repository);

    final change = controller.changeRole(userId: _alice, powerLevel: 80);
    await _settleDialog(tester);
    repository.pending.completeError(
      const RoomMembersFailedException('M_UNKNOWN: boom'),
    );
    await change;
    await _settleDialog(tester);

    expect(find.textContaining('boom'), findsNothing);
    expect(
      find.text(
        L10n.of(
          tester.element(find.byType(ChatDetails)),
        )!.oopsSomethingWentWrong,
      ),
      findsOneWidget,
    );
  });

  testWidgets('a forbidden removal shows the ban permission error', (
    tester,
  ) async {
    final controller = await _pumpDetails(tester, repository);

    final remove = controller.removeMembers([_alice]);
    await _settleDialog(tester);
    expect(find.byType(ProgressDialog), findsOneWidget);

    repository.pending.completeError(
      const RoomMembersPermissionDeniedException(),
    );
    await remove;
    await _settleDialog(tester);

    expect(find.byType(ProgressDialog), findsNothing);
    expect(
      find.text(
        L10n.of(
          tester.element(find.byType(ChatDetails)),
        )!.permissionErrorBanUser,
      ),
      findsOneWidget,
    );
  });

  testWidgets('a partial removal names the members not removed', (
    tester,
  ) async {
    final controller = await _pumpDetails(tester, repository);

    final remove = controller.removeMembers([_alice, '@bob:example.com']);
    await _settleDialog(tester);
    repository.pending.completeError(
      const RoomMembersNotBannedException([_alice]),
    );
    await remove;
    await _settleDialog(tester);

    expect(find.byType(ProgressDialog), findsNothing);
    expect(
      find.text(
        L10n.of(
          tester.element(find.byType(ChatDetails)),
        )!.membersNotRemoved(_alice),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an unban is left to the Removed page', (tester) async {
    final controller = await _pumpDetails(tester, repository);

    final unban = controller.unban(_alice);
    await _settleDialog(tester);
    expect(find.byType(ProgressDialog), findsNothing);

    repository.pending.completeError(
      const RoomMembersFailedException('unban failed'),
    );
    await unban;
    await _settleDialog(tester);

    expect(find.byType(SnackBar), findsNothing);
  });
}
