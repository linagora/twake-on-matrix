import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_view.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/while_pinned_bar_shows.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'pinned_bar_harness.dart';
import 'pins_fakes.dart';

void main() {
  const spaceKey = Key('pinned bar space');
  late ({PinsClient client, PinsRoom room}) fixture;
  late FakePinsChatController screen;

  setUp(() {
    getIt
      ..registerFactory(() => ChatGetPinnedEventsInteractor())
      ..registerSingleton(ResponsiveUtils());
    fixture = roomWithThreads();
    fixture.room.pinned = [pinsRoomMessageId];
    screen = FakePinsChatController(fixture.room);
  });

  tearDown(() async {
    screen.disposeFakes();
    await getIt.reset();
  });

  Future<void> pumpRoomScreen(WidgetTester tester) => pumpPinnedBar(
    tester,
    routes: [
      GoRoute(
        path: '/rooms/:roomid',
        builder: (_, _) => Scaffold(
          body: Column(
            children: [
              WhilePinnedBarShows(
                controller: screen,
                child: const SizedBox(key: spaceKey, height: 48),
              ),
              PinnedEventsView(screen),
            ],
          ),
        ),
      ),
    ],
    initialLocation: '/rooms/$pinsRoomId',
  );

  testWidgets('a room with pins reserves no space before its bar loads', (
    tester,
  ) async {
    await pumpRoomScreen(tester);
    screen.pinnedEventsController.getPinnedMessageAction(
      roomId: pinsRoomId,
      client: fixture.client,
      isInitial: true,
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(pinnedText('a room message'), findsNothing);
    expect(find.byKey(spaceKey), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('the space shows together with the bar once the pins load', (
    tester,
  ) async {
    await pumpRoomScreen(tester);
    screen.pinnedEventsController.getPinnedMessageAction(
      roomId: pinsRoomId,
      client: fixture.client,
      isInitial: true,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(pinnedText('a room message'), findsOneWidget);
    expect(find.byKey(spaceKey), findsOneWidget);
  });

  testWidgets('the bar stays while the pins load again', (tester) async {
    await pumpRoomScreen(tester);
    screen.pinnedEventsController.getPinnedMessageAction(
      roomId: pinsRoomId,
      client: fixture.client,
      eventId: pinsRoomMessageId,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    fixture.room.eventLoadTime = const Duration(seconds: 1);
    screen.pinnedEventsController.getPinnedMessageAction(
      roomId: pinsRoomId,
      client: fixture.client,
      isInitial: true,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));

    expect(pinnedText('a room message'), findsOneWidget);
    expect(find.byKey(spaceKey), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(pinnedText('a room message'), findsOneWidget);
  });

  testWidgets('unpinning the last pin hides the space with the bar', (
    tester,
  ) async {
    await pumpRoomScreen(tester);
    screen.pinnedEventsController.getPinnedMessageAction(
      roomId: pinsRoomId,
      client: fixture.client,
      isInitial: true,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    fixture.room.pinned = [];
    screen.pinnedEventsController.getPinnedMessageAction(
      roomId: pinsRoomId,
      client: fixture.client,
      isUnpin: true,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.byKey(spaceKey), findsNothing);
  });
}
