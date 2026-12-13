import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/room/download_media_file_interactor.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer_view.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

class _FakeRoom extends Fake implements Room {
  @override
  String get id => '!room:server';

  bool encryptedRoom = false;

  @override
  bool get encrypted => encryptedRoom;

  @override
  Event? get lastEvent => null;
}

class _FakeClient extends Fake implements Client {
  _FakeClient(this.initialContext);

  final EventContext initialContext;
  final olderPage = Completer<GetRoomEventsResponse>();
  int olderRequests = 0;
  int newerRequests = 0;
  GetRoomEventsResponse? newerResponse;
  Completer<GetRoomEventsResponse>? newerGate;
  GetRoomEventsResponse Function(String? from)? olderAnswer;
  GetRoomEventsResponse Function(String? from)? newerAnswer;
  bool encrypting = false;

  @override
  bool get encryptionEnabled => encrypting;

  @override
  Encryption? get encryption => encrypting ? _FakeEncryption() : null;

  @override
  Future<EventContext> getEventContext(
    String roomId,
    String eventId, {
    int? limit,
    String? filter,
  }) async => initialContext;

  @override
  Future<GetRoomEventsResponse> getRoomEvents(
    String roomId,
    Direction dir, {
    String? from,
    String? to,
    int? limit,
    String? filter,
  }) {
    if (dir == Direction.f) newerRequests++;
    if (dir == Direction.f && newerGate != null) return newerGate!.future;
    if (dir == Direction.f && newerAnswer != null) {
      return Future.value(newerAnswer!(from));
    }
    if (dir == Direction.f && newerResponse != null) {
      return Future.value(newerResponse);
    }
    if (dir == Direction.b) olderRequests++;
    if (dir == Direction.b && olderAnswer != null) {
      return Future.value(olderAnswer!(from));
    }
    return olderPage.future;
  }
}

MatrixEvent _image(String id, int ts) => MatrixEvent(
  type: EventTypes.Message,
  eventId: id,
  senderId: '@alice:server',
  originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
  content: {'msgtype': MessageTypes.Image, 'body': '$id.png'},
);

// Decrypts every encrypted event into the image it stands for.
class _FakeEncryption extends Fake implements Encryption {
  @override
  Future<Event> decryptRoomEvent(
    Event event, {
    bool store = false,
    EventUpdateType updateType = EventUpdateType.timeline,
  }) async => Event.fromMatrixEvent(
    _image(event.eventId, event.originServerTs.millisecondsSinceEpoch),
    event.room,
  );
}

MatrixEvent _text(String id, int ts) => MatrixEvent(
  type: EventTypes.Message,
  eventId: id,
  senderId: '@alice:server',
  originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
  content: {'msgtype': MessageTypes.Text, 'body': id},
);

MatrixEvent _secret(String id, int ts) => MatrixEvent(
  type: EventTypes.Encrypted,
  eventId: id,
  senderId: '@alice:server',
  originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
  content: {'algorithm': 'm.megolm.v1.aes-sha2'},
);

// Same controller and loading logic, without the page view (which needs the
// app's service locator).
class _ViewerWithoutUi extends MediaViewer {
  const _ViewerWithoutUi({required super.event});

  @override
  ConsumerState<MediaViewer> createState() => _ControllerWithoutUi();
}

class _ControllerWithoutUi extends MediaViewerController {
  @override
  Widget build(BuildContext context) => const SizedBox();
}

// The real page view and thumbnails, with the app's services faked.
class _ViewerWithView extends MediaViewer {
  const _ViewerWithView({required super.event});

  @override
  ConsumerState<MediaViewer> createState() => _ControllerWithView();
}

class _ControllerWithView extends MediaViewerController {
  @override
  Widget build(BuildContext context) => MediaViewerView(controller: this);
}

class _NoDownload extends DownloadMediaFileInteractor {
  @override
  Stream<Either<Failure, Success>> execute({
    required Event event,
    bool getThumbnail = false,
  }) => const Stream.empty();
}

// Image loading indicators animate forever, so pumpAndSettle never returns.
Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets(
    'asking twice for older media while a request is running sends one request',
    (tester) async {
      final room = _FakeRoom();
      // 8 images already loaded so the viewer does not page on its own.
      final before = [for (var i = 0; i < 8; i++) _image('\$old$i', 100 - i)];
      final opened = _image('\$opened', 200);
      final client = _FakeClient(
        EventContext(
          event: opened,
          eventsBefore: before,
          eventsAfter: const [],
          start: 'older-token',
          end: null,
        ),
      );
      addTearDown(() {
        if (!client.olderPage.isCompleted) {
          client.olderPage.complete(
            GetRoomEventsResponse(start: '', chunk: const []),
          );
        }
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [activeMatrixClientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: _ViewerWithoutUi(event: Event.fromMatrixEvent(opened, room)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final controller = tester.state<MediaViewerController>(
        find.byType(_ViewerWithoutUi),
      );
      expect(controller.mediaEvents.length, greaterThanOrEqualTo(7));

      unawaited(controller.loadMore(Direction.b));
      unawaited(controller.loadMore(Direction.b));
      await tester.pump();

      expect(client.olderRequests, 1);
    },
  );

  testWidgets('loading newer media keeps the image the user is looking at', (
    tester,
  ) async {
    final room = _FakeRoom();
    final before = [for (var i = 0; i < 8; i++) _image('\$old$i', 100 - i)];
    final opened = _image('\$opened', 200);
    final client =
        _FakeClient(
            EventContext(
              event: opened,
              eventsBefore: before,
              eventsAfter: const [],
              start: 'older-token',
              end: 'newer-token',
            ),
          )
          ..newerResponse = GetRoomEventsResponse(
            start: 'newer-token',
            end: 'newer-token-2',
            chunk: [_image('\$new1', 300), _image('\$new2', 301)],
          );
    addTearDown(() {
      if (!client.olderPage.isCompleted) {
        client.olderPage.complete(
          GetRoomEventsResponse(start: '', chunk: const []),
        );
      }
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: _ViewerWithoutUi(event: Event.fromMatrixEvent(opened, room)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final controller = tester.state<MediaViewerController>(
      find.byType(_ViewerWithoutUi),
    );
    expect(
      controller.mediaEvents[controller.currentPage.value].eventId,
      '\$opened',
    );

    await controller.loadMore(Direction.f);
    await tester.pump();

    expect(controller.mediaEvents.length, greaterThan(9));
    expect(
      controller.mediaEvents[controller.currentPage.value].eventId,
      '\$opened',
    );
  });

  testWidgets(
    'when a load adds little, the viewer keeps loading until it is 3 pages '
    'ahead of the older edge',
    (tester) async {
      final room = _FakeRoom();
      // The opened image sits 1 page from the older edge: 8 newer images
      // above it, 1 older image below it, so nothing pages on its own.
      final newer = [for (var i = 0; i < 8; i++) _image('\$new$i', 300 + i)];
      final opened = _image('\$opened', 200);
      final client = _FakeClient(
        EventContext(
          event: opened,
          eventsBefore: [_image('\$old', 100)],
          eventsAfter: newer,
          start: 'older-token',
          end: null,
        ),
      );
      // Each call brings 1 image and a new token, 3 times; then no more.
      var calls = 0;
      client.olderAnswer = (from) {
        calls++;
        if (calls > 3) {
          return GetRoomEventsResponse(start: from!, chunk: const []);
        }
        return GetRoomEventsResponse(
          start: from!,
          end: 'older-token-$calls',
          chunk: [_image('\$more$calls', 50 - calls)],
        );
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [activeMatrixClientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: _ViewerWithoutUi(event: Event.fromMatrixEvent(opened, room)),
          ),
        ),
      );

      // No manual call: opening the viewer near the older edge is enough.
      await tester.pumpAndSettle();

      final controller = tester.state<MediaViewerController>(
        find.byType(_ViewerWithoutUi),
      );
      expect(client.olderRequests, greaterThanOrEqualTo(3));
      // 8 newer + opened + 1 older at the start, then 3 loaded.
      expect(controller.mediaEvents.length, 10 + 3);
    },
  );

  testWidgets(
    'jumping to the first page from a middle page loads newer media',
    (tester) async {
      getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
      getIt.registerSingleton<DownloadMediaFileInteractor>(_NoDownload());
      addTearDown(getIt.reset);
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final room = _FakeRoom();
      // 5 newer, the opened image, 5 older: page 5 of 11, far from both edges.
      final newer = [for (var i = 0; i < 5; i++) _image('\$new$i', 300 + i)];
      final older = [for (var i = 0; i < 5; i++) _image('\$old$i', 100 - i)];
      final opened = _image('\$opened', 200);
      final client =
          _FakeClient(
              EventContext(
                event: opened,
                eventsBefore: older,
                eventsAfter: newer,
                start: 'older-token',
                end: 'newer-token',
              ),
            )
            ..newerResponse = GetRoomEventsResponse(
              start: 'newer-token',
              chunk: const [],
            );
      addTearDown(() {
        if (!client.olderPage.isCompleted) {
          client.olderPage.complete(
            GetRoomEventsResponse(start: '', chunk: const []),
          );
        }
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [activeMatrixClientProvider.overrideWithValue(client)],
          child: MaterialApp(
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: _ViewerWithView(event: Event.fromMatrixEvent(opened, room)),
          ),
        ),
      );
      await _pumpFrames(tester);

      final controller = tester.state<MediaViewerController>(
        find.byType(_ViewerWithView),
      );
      expect(controller.currentPage.value, 5);
      expect(client.newerRequests, 0);

      controller.pageController.jumpToPage(0);
      await _pumpFrames(tester);

      expect(controller.currentPage.value, 0);
      expect(client.newerRequests, greaterThanOrEqualTo(1));
    },
  );

  // The opened image sits 1 page from the older edge: 8 newer images above
  // it, 1 older image below it, so opening the viewer starts an older load.
  Future<(_FakeClient, MediaViewerController)> openNearOlderEdge(
    WidgetTester tester, {
    bool encrypted = false,
    void Function(_FakeClient client)? arrange,
  }) async {
    final room = _FakeRoom()..encryptedRoom = encrypted;
    final newer = [for (var i = 0; i < 8; i++) _image('\$new$i', 300 + i)];
    final opened = _image('\$opened', 200);
    final client = _FakeClient(
      EventContext(
        event: opened,
        eventsBefore: [_image('\$old', 100)],
        eventsAfter: newer,
        start: 'older-token',
        end: null,
      ),
    )..encrypting = encrypted;
    arrange?.call(client);
    addTearDown(() {
      if (!client.olderPage.isCompleted) {
        client.olderPage.complete(
          GetRoomEventsResponse(start: '', chunk: const []),
        );
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: _ViewerWithoutUi(event: Event.fromMatrixEvent(opened, room)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return (
      client,
      tester.state<MediaViewerController>(find.byType(_ViewerWithoutUi)),
    );
  }

  testWidgets('closing the viewer while older media load, then the request '
      'ending with nothing, raises no error', (tester) async {
    final (client, _) = await openNearOlderEdge(tester);
    expect(client.olderRequests, 1);

    await tester.pumpWidget(const SizedBox());
    client.olderPage.complete(
      GetRoomEventsResponse(start: '', chunk: const []),
    );
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a gallery opened on its first page preloads newer media '
      'without any swipe', (tester) async {
    final room = _FakeRoom();
    // The opened image is the newest of 8: page 0, nothing newer loaded.
    final older = [for (var i = 0; i < 7; i++) _image('\$old$i', 100 - i)];
    final opened = _image('\$opened', 200);
    final client =
        _FakeClient(
            EventContext(
              event: opened,
              eventsBefore: older,
              eventsAfter: const [],
              start: null,
              end: 'newer-token',
            ),
          )
          ..newerResponse = GetRoomEventsResponse(
            start: 'newer-token',
            chunk: const [],
          );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: _ViewerWithoutUi(event: Event.fromMatrixEvent(opened, room)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(client.newerRequests, greaterThanOrEqualTo(1));
  });

  testWidgets('a failed older request does not end paging: a later trigger '
      'asks again with the same token', (tester) async {
    final froms = <String?>[];
    final (client, controller) = await openNearOlderEdge(
      tester,
      arrange: (c) => c.olderAnswer = (from) {
        froms.add(from);
        if (froms.length == 1) throw Exception('offline');
        return GetRoomEventsResponse(start: from!, chunk: const []);
      },
    );
    await tester.pumpAndSettle();
    final before = client.olderRequests;
    expect(before, greaterThanOrEqualTo(1));

    await controller.loadMore(Direction.b);

    expect(client.olderRequests, greaterThan(before));
    expect(froms.last, 'older-token');
  });

  testWidgets('a response without end does end paging in that direction', (
    tester,
  ) async {
    final (client, controller) = await openNearOlderEdge(
      tester,
      arrange: (c) => c.olderAnswer = (from) =>
          GetRoomEventsResponse(start: from!, chunk: [_image('\$last', 50)]),
    );
    await tester.pumpAndSettle();
    final before = client.olderRequests;

    await controller.loadMore(Direction.b);

    expect(client.olderRequests, before);
  });

  testWidgets('media added by the newer direction do not make the older '
      'direction start another round', (tester) async {
    final room = _FakeRoom();
    // 3 newer, opened, 3 older: page 3 of 7 is within 3 pages of both ends.
    final newer = [for (var i = 0; i < 3; i++) _image('\$new$i', 300 + i)];
    final older = [for (var i = 0; i < 3; i++) _image('\$old$i', 100 - i)];
    final opened = _image('\$opened', 200);
    var newerCalls = 0;
    var olderCalls = 0;
    final client =
        _FakeClient(
            EventContext(
              event: opened,
              eventsBefore: older,
              eventsAfter: newer,
              start: 'older-token',
              end: 'newer-token',
            ),
          )
          ..newerAnswer = (from) {
            newerCalls++;
            return GetRoomEventsResponse(
              start: from!,
              end: newerCalls == 1 ? 'newer-token-2' : null,
              chunk: newerCalls == 1 ? [_image('\$newest', 400)] : const [],
            );
          }
          // Older pages hold text only, with a token left every time.
          ..olderAnswer = (from) {
            olderCalls++;
            return GetRoomEventsResponse(
              start: from!,
              end: 'older-token-$olderCalls',
              chunk: [_text('\$text$olderCalls', 10)],
            );
          };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: _ViewerWithoutUi(event: Event.fromMatrixEvent(opened, room)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // One round is the first request and 10 retries.
    expect(client.olderRequests, lessThanOrEqualTo(11));
  });

  testWidgets('after a run of text-only pages with a token left, the next '
      'trigger at the edge goes on and finds the media', (tester) async {
    var olderCalls = 0;
    final (client, controller) = await openNearOlderEdge(
      tester,
      arrange: (c) => c.olderAnswer = (from) {
        olderCalls++;
        return GetRoomEventsResponse(
          start: from!,
          end: 'older-token-$olderCalls',
          chunk: [
            olderCalls <= 11
                ? _text('\$text$olderCalls', 10)
                : _image('\$deep', 5),
          ],
        );
      },
    );
    await tester.pumpAndSettle();
    // The work of one trigger stays bounded.
    expect(client.olderRequests, lessThanOrEqualTo(11));
    expect(controller.mediaEvents.any((e) => e.eventId == '\$deep'), isFalse);

    // The user swipes away and back to the last page.
    controller.currentPage.value = 5;
    controller.currentPage.value = controller.mediaEvents.length - 1;
    await tester.pumpAndSettle();

    expect(controller.mediaEvents.any((e) => e.eventId == '\$deep'), isTrue);
    expect(client.olderRequests, lessThanOrEqualTo(22));
  });

  testWidgets('in an encrypted room the media are still found when paging', (
    tester,
  ) async {
    final (_, controller) = await openNearOlderEdge(
      tester,
      encrypted: true,
      arrange: (c) => c.olderAnswer = (from) =>
          GetRoomEventsResponse(start: from!, chunk: [_secret('\$sealed', 50)]),
    );
    await tester.pumpAndSettle();

    expect(
      controller.mediaEvents.where((e) => e.eventId == '\$sealed'),
      hasLength(1),
    );
  });

  testWidgets('when newer media are prepended, the highlighted thumbnail keeps '
      'its place on screen', (tester) async {
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    getIt.registerSingleton<DownloadMediaFileInteractor>(_NoDownload());
    addTearDown(getIt.reset);
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final room = _FakeRoom();
    // 2 newer, the opened image, 8 older: the opened one is page 2.
    final newer = [for (var i = 0; i < 2; i++) _image('\$new$i', 300 + i)];
    final older = [for (var i = 0; i < 8; i++) _image('\$old$i', 100 - i)];
    final opened = _image('\$opened', 200);
    final gate = Completer<GetRoomEventsResponse>();
    final client = _FakeClient(
      EventContext(
        event: opened,
        eventsBefore: older,
        eventsAfter: newer,
        start: null,
        end: 'newer-token',
      ),
    )..newerGate = gate;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: _ViewerWithView(event: Event.fromMatrixEvent(opened, room)),
        ),
      ),
    );
    await _pumpFrames(tester);
    final controller = tester.state<MediaViewerController>(
      find.byType(_ViewerWithView),
    );
    final thumbnail = find.byWidgetPredicate(
      (w) => w is MxcImage && w.event?.eventId == '\$opened',
    );
    final before = tester.getRect(thumbnail).left;
    final count = controller.mediaEvents.length;

    gate.complete(
      GetRoomEventsResponse(
        start: 'newer-token',
        chunk: [for (var i = 0; i < 3; i++) _image('\$newest$i', 400 + i)],
      ),
    );
    await _pumpFrames(tester);

    expect(controller.mediaEvents.length, count + 3);
    expect(
      controller.mediaEvents[controller.currentPage.value].eventId,
      '\$opened',
    );
    expect(tester.getRect(thumbnail).left, moreOrLessEquals(before));
  });

  testWidgets('a failed first expansion in initMediaEvents does not end '
      'paging', (tester) async {
    final room = _FakeRoom();
    // Only 2 media: the opening asks for more, and that request fails.
    final opened = _image('\$opened', 200);
    final froms = <String?>[];
    final client =
        _FakeClient(
            EventContext(
              event: opened,
              eventsBefore: [_image('\$old', 100)],
              eventsAfter: const [],
              start: 'older-token',
              end: null,
            ),
          )
          ..olderAnswer = (from) {
            froms.add(from);
            if (froms.length == 1) throw Exception('offline');
            return GetRoomEventsResponse(
              start: from!,
              chunk: [_image('\$deeper', 50)],
            );
          };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: _ViewerWithoutUi(event: Event.fromMatrixEvent(opened, room)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final controller = tester.state<MediaViewerController>(
      find.byType(_ViewerWithoutUi),
    );

    expect(froms.length, greaterThanOrEqualTo(2));
    expect(froms.every((f) => f == 'older-token'), isTrue);
    expect(controller.mediaEvents.any((e) => e.eventId == '\$deeper'), isTrue);
  });
}
