import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

class _FakeRoom extends Fake implements Room {
  @override
  String get id => '!room:server';

  @override
  bool get encrypted => false;

  @override
  Event? get lastEvent => null;
}

class _FakeClient extends Fake implements Client {
  _FakeClient(this.initialContext);

  final EventContext initialContext;
  final olderPage = Completer<GetRoomEventsResponse>();
  int olderRequests = 0;
  GetRoomEventsResponse? newerResponse;

  @override
  bool get encryptionEnabled => false;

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
    if (dir == Direction.f && newerResponse != null) {
      return Future.value(newerResponse);
    }
    if (dir == Direction.b) olderRequests++;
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
}
