import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/domain/usecase/room/ban_user_interactor.dart';
import 'package:twake_chat/domain/usecase/room/timeline_search_event_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import 'chat_details_share_link_test.mocks.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

const _roomId = '!group:example.com';
const _aliasLink = 'https://matrix.to/#/%23team%3Aexample.com';
const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

MockRoom _groupWithAlias(String alias) {
  final client = MockClient();
  final room = MockRoom();
  when(room.canonicalAlias).thenReturn(alias);
  when(client.getRoomById(_roomId)).thenReturn(room);
  when(client.onEvent).thenReturn(CachedStreamController());
  when(client.onSync).thenReturn(CachedStreamController());
  when(room.id).thenReturn(_roomId);
  when(room.client).thenReturn(client);
  when(room.onUpdate).thenReturn(CachedStreamController());
  when(room.isSpace).thenReturn(false);
  when(room.encrypted).thenReturn(true);
  when(room.ownPowerLevel).thenReturn(PowerLevel(0));
  when(room.getState(EventTypes.RoomPowerLevels)).thenReturn(
    StrippedStateEvent(
      type: EventTypes.RoomPowerLevels,
      content: {'state_default': 50, 'events_default': 0, 'ban': 50},
      senderId: '@admin:example.com',
      stateKey: '',
    ),
  );
  when(room.getParticipants()).thenReturn([]);
  when(room.summary).thenReturn(RoomSummary.fromJson({}));
  when(room.getLocalizedDisplayname(any)).thenReturn('Group');
  when(room.getTimeline()).thenAnswer((_) async => MockTimeline());
  return room;
}

Future<void> _pumpDetails(WidgetTester tester, MockRoom room) async {
  final client = room.client;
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

Future<void> _tapShare(WidgetTester tester) async {
  await tester.tap(find.text('Share'));
  await tester.pumpAndSettle();
}

List<Object?> _recordClipboard() {
  final copied = <Object?>[];
  _messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      copied.add((call.arguments as Map)['text']);
    }
    return null;
  });
  return copied;
}

void _registerServices() {
  GetIt.instance
    ..registerSingleton(ResponsiveUtils())
    ..registerSingleton<BanUserInteractor>(MockBanUserInteractor())
    ..registerSingleton<TimelineSearchEventInteractor>(
      MockTimelineSearchEventInteractor(),
    );
}

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<Timeline>(),
  MockSpec<BanUserInteractor>(),
  MockSpec<TimelineSearchEventInteractor>(),
])
void main() {
  late List<Object?> shared;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    _registerServices();
    shared = [];
    _messenger.setMockMethodCallHandler(_shareChannel, (call) async {
      shared.add((call.arguments as Map)['text']);
      return 'dev.fluttercommunity.plus/share/unavailable';
    });
  });

  tearDown(() {
    _messenger.setMockMethodCallHandler(_shareChannel, null);
    _messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    GetIt.instance.reset();
    PlatformInfos.isTestingForIOS = false;
  });

  testWidgets('shares the alias link of a group', (tester) async {
    await _pumpDetails(tester, _groupWithAlias('#team:example.com'));

    await _tapShare(tester);

    expect(shared, [_aliasLink]);
  });

  testWidgets(
    'shares the room id link when the alias belongs to a Twake Space',
    (tester) async {
      await _pumpDetails(tester, _groupWithAlias('#twake-space-1:example.com'));

      await _tapShare(tester);

      expect(shared, [
        'https://matrix.to/#/!group%3Aexample.com?via=example.com',
      ]);
    },
  );

  _tileVisibilityTests();

  testWidgets('copies the link when the share sheet fails', (tester) async {
    _messenger.setMockMethodCallHandler(
      _shareChannel,
      (_) async => throw PlatformException(code: 'x'),
    );
    final copied = _recordClipboard();
    await _pumpDetails(tester, _groupWithAlias('#team:example.com'));

    await _tapShare(tester);

    expect(find.text('Link copied'), findsOneWidget);
    expect(copied, [_aliasLink]);
  });

  testWidgets('copies the link on desktop without the share sheet', (
    tester,
  ) async {
    PlatformInfos.isTestingForIOS = false;
    final copied = _recordClipboard();
    await _pumpDetails(tester, _groupWithAlias('#team:example.com'));

    await _tapShare(tester);

    expect(shared, isEmpty);
    expect(find.text('Link copied'), findsOneWidget);
    expect(copied, [_aliasLink]);
  });
}

void _tileVisibilityTests() {
  testWidgets('shows the Share tile to an editor', (tester) async {
    final room = _groupWithAlias('#team:example.com');
    when(room.ownPowerLevel).thenReturn(PowerLevel(100));
    await _pumpDetails(tester, room);

    expect(find.text('Share'), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);
  });

  testWidgets('shows the Share tile in a space', (tester) async {
    final room = _groupWithAlias('#team:example.com');
    when(room.isSpace).thenReturn(true);
    await _pumpDetails(tester, room);

    expect(find.text('Share'), findsOneWidget);
  });
}
