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
  _FakeClient({
    required this.context,
    this.olderPages = const [],
    this.newerPages = const [],
  });

  final EventContext context;
  final List<GetRoomEventsResponse> olderPages;
  final List<GetRoomEventsResponse> newerPages;
  Completer<void>? gate;
  int messageCalls = 0;

  @override
  bool get encryptionEnabled => false;

  @override
  Future<EventContext> getEventContext(
    String roomId,
    String eventId, {
    int? limit,
    String? filter,
  }) async => context;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #getRoomEvents) {
      return super.noSuchMethod(invocation);
    }
    return _roomEvents(
      invocation.positionalArguments[1] as Direction,
      invocation.namedArguments[#from] as String?,
    );
  }

  Future<GetRoomEventsResponse> _roomEvents(Direction dir, String? from) async {
    messageCalls++;
    await gate?.future;
    return (dir == Direction.b ? olderPages : newerPages).firstWhere(
      (page) => page.start == from,
    );
  }
}

class _OrderViewer extends MediaViewer {
  const _OrderViewer({required super.event});

  @override
  ConsumerState<MediaViewer> createState() => _OrderViewerController();
}

class _OrderViewerController extends MediaViewerController {
  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: pageController,
    onPageChanged: onPageChanged,
    itemCount: mediaEvents.length,
    itemBuilder: (_, index) => Text(mediaEvents[index].eventId),
  );
}

MatrixEvent _image(int position) => MatrixEvent(
  type: EventTypes.Message,
  content: {
    'msgtype': MessageTypes.Image,
    'body': 'photo$position.png',
    'url': 'mxc://server/photo$position',
  },
  senderId: '@alice:server',
  eventId: 'photo$position',
  originServerTs: DateTime(2026, 1, 1, 0, position),
);

MatrixEvent _text(int position) => MatrixEvent(
  type: EventTypes.Message,
  content: {'msgtype': MessageTypes.Text, 'body': 'text$position'},
  senderId: '@alice:server',
  eventId: 'text$position',
  originServerTs: DateTime(2026, 1, 1, 0, position),
);

Event _openedEvent(int position) =>
    Event.fromMatrixEvent(_image(position), _FakeRoom());

List<String> _ids(List<Event> events) => events.map((e) => e.eventId).toList();

EventContext _sevenPhotosContext({String? start, String? end}) => EventContext(
  event: _image(3),
  eventsBefore: [_image(2), _image(1), _image(0)],
  eventsAfter: [_image(4), _image(5), _image(6)],
  start: start,
  end: end,
);

Future<MediaViewerController> _openViewer(
  WidgetTester tester, {
  required int opened,
  required _FakeClient client,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [activeMatrixClientProvider.overrideWithValue(client)],
      child: MaterialApp(home: _OrderViewer(event: _openedEvent(opened))),
    ),
  );
  await tester.pump();
  await tester.pump();
  return tester.state<MediaViewerController>(find.byType(_OrderViewer));
}

void main() {
  group('MediaViewer media order', () {
    testWidgets('keeps newest first when the first context is short and '
        'older photos are fetched to fill it', (tester) async {
      final client = _FakeClient(
        context: EventContext(
          event: _image(3),
          eventsBefore: [_image(2)],
          eventsAfter: [_image(4)],
          start: 'older-1',
          end: null,
        ),
        olderPages: [
          GetRoomEventsResponse(
            chunk: [_image(1), _image(0)],
            start: 'older-1',
            end: null,
          ),
        ],
      );

      final controller = await _openViewer(tester, opened: 3, client: client);

      expect(_ids(controller.mediaEvents), [
        'photo4',
        'photo3',
        'photo2',
        'photo1',
        'photo0',
      ]);
    });

    testWidgets('keeps newest first when newer photos are fetched to fill '
        'the first context', (tester) async {
      final client = _FakeClient(
        context: EventContext(
          event: _image(3),
          eventsBefore: [_image(2)],
          eventsAfter: [_image(4)],
          start: null,
          end: 'newer-1',
        ),
        newerPages: [
          GetRoomEventsResponse(
            chunk: [_image(5), _image(6)],
            start: 'newer-1',
            end: null,
          ),
        ],
      );

      final controller = await _openViewer(tester, opened: 3, client: client);

      expect(_ids(controller.mediaEvents), [
        'photo6',
        'photo5',
        'photo4',
        'photo3',
        'photo2',
      ]);
    });

    testWidgets('lands on the opened photo after the list is expanded', (
      tester,
    ) async {
      final client = _FakeClient(
        context: EventContext(
          event: _image(3),
          eventsBefore: [_image(2)],
          eventsAfter: [_image(4)],
          start: 'older-1',
          end: null,
        ),
        olderPages: [
          GetRoomEventsResponse(
            chunk: [_image(1), _image(0)],
            start: 'older-1',
            end: null,
          ),
        ],
      );

      final controller = await _openViewer(tester, opened: 3, client: client);

      expect(controller.currentPage.value, 1);
      expect(controller.mediaEvents[1].eventId, 'photo3');
    });

    testWidgets('load more appends older photos and prepends newer photos '
        'keeping newest first', (tester) async {
      final client = _FakeClient(
        context: EventContext(
          event: _image(3),
          eventsBefore: [_image(2), _image(1), _image(0)],
          eventsAfter: [_image(4), _image(5), _image(6)],
          start: 'older-1',
          end: 'newer-1',
        ),
        olderPages: [
          GetRoomEventsResponse(
            chunk: [_image(-1), _image(-2)],
            start: 'older-1',
            end: null,
          ),
        ],
        newerPages: [
          GetRoomEventsResponse(
            chunk: [_image(7), _image(8)],
            start: 'newer-1',
            end: null,
          ),
        ],
      );
      final controller = await _openViewer(tester, opened: 3, client: client);

      // Opened on page 3 of 7, the gallery preloads both directions itself;
      // asking again must not load the same pages twice.
      await controller.loadMore(Direction.b);
      await controller.loadMore(Direction.f);

      expect(
        controller.mediaEvents[controller.currentPage.value].eventId,
        'photo3',
      );
      expect(_ids(controller.mediaEvents), [
        'photo8',
        'photo7',
        'photo6',
        'photo5',
        'photo4',
        'photo3',
        'photo2',
        'photo1',
        'photo0',
        'photo-1',
        'photo-2',
      ]);
    });

    testWidgets('leaves out messages that are not media when photos are '
        'fetched to fill the first context', (tester) async {
      final client = _FakeClient(
        context: EventContext(
          event: _image(3),
          start: 'older-1',
          end: 'newer-1',
        ),
        olderPages: [
          GetRoomEventsResponse(
            chunk: [_text(2), _image(1)],
            start: 'older-1',
            end: null,
          ),
        ],
        newerPages: [
          GetRoomEventsResponse(
            chunk: [_text(4), _image(5)],
            start: 'newer-1',
            end: null,
          ),
        ],
      );

      final controller = await _openViewer(tester, opened: 3, client: client);

      expect(_ids(controller.mediaEvents), ['photo5', 'photo3', 'photo1']);
    });

    testWidgets('a single photo room shows it and requests nothing', (
      tester,
    ) async {
      final client = _FakeClient(
        context: EventContext(event: _image(3), start: null, end: null),
      );

      final controller = await _openViewer(tester, opened: 3, client: client);

      expect(_ids(controller.mediaEvents), ['photo3']);
      expect(controller.currentPage.value, 0);
      expect(client.messageCalls, 0);
    });

    testWidgets('skips an empty page and keeps following the token', (
      tester,
    ) async {
      final client = _FakeClient(
        context: EventContext(event: _image(3), start: 'older-1', end: null),
        olderPages: [
          GetRoomEventsResponse(chunk: [], start: 'older-1', end: 'older-2'),
          GetRoomEventsResponse(
            chunk: [_image(1), _image(0)],
            start: 'older-2',
            end: null,
          ),
        ],
      );

      final controller = await _openViewer(tester, opened: 3, client: client);

      expect(_ids(controller.mediaEvents), ['photo3', 'photo1', 'photo0']);
    });

    testWidgets('stops when the server returns the same token with no '
        'photos', (tester) async {
      final client = _FakeClient(
        context: _sevenPhotosContext(start: 'older-1'),
        olderPages: [
          GetRoomEventsResponse(chunk: [], start: 'older-1', end: 'older-1'),
        ],
      );
      final controller = await _openViewer(tester, opened: 3, client: client);

      await controller.loadMore(Direction.b);

      expect(client.messageCalls, 1);
      expect(controller.backwardToken, isNull);
    });

    testWidgets('a second load more of the same direction while one is '
        'running adds nothing twice', (tester) async {
      final client = _FakeClient(
        context: _sevenPhotosContext(end: 'newer-1'),
        newerPages: [
          GetRoomEventsResponse(
            chunk: [_image(7), _image(8)],
            start: 'newer-1',
            end: null,
          ),
        ],
      );
      final controller = await _openViewer(tester, opened: 3, client: client);
      client.gate = Completer<void>();

      final first = controller.loadMore(Direction.f);
      final second = controller.loadMore(Direction.f);
      client.gate!.complete();
      await Future.wait([first, second]);

      expect(_ids(controller.mediaEvents).where((id) => id == 'photo7'), [
        'photo7',
      ]);
    });

    testWidgets('prepending newer photos keeps the visible photo and its '
        'index', (tester) async {
      final client = _FakeClient(
        context: EventContext(
          event: _image(6),
          eventsBefore: [
            _image(5),
            _image(4),
            _image(3),
            _image(2),
            _image(1),
            _image(0),
          ],
          start: null,
          end: 'newer-1',
        ),
        newerPages: [
          GetRoomEventsResponse(
            chunk: [_image(7), _image(8)],
            start: 'newer-1',
            end: null,
          ),
        ],
      );
      final controller = await _openViewer(tester, opened: 6, client: client);
      expect(find.text('photo6'), findsOneWidget);

      await controller.loadMore(Direction.f);
      await tester.pump();

      expect(find.text('photo6'), findsOneWidget);
      expect(controller.currentPage.value, 2);
      expect(
        controller.mediaEvents[controller.currentPage.value].eventId,
        'photo6',
      );
    });

    testWidgets('stops filling the first context when the server returns the '
        'same token with no photos', (tester) async {
      final client = _FakeClient(
        context: EventContext(event: _image(3), start: null, end: 'newer-1'),
        newerPages: [
          GetRoomEventsResponse(chunk: [], start: 'newer-1', end: 'newer-1'),
        ],
      );

      final controller = await _openViewer(tester, opened: 3, client: client);

      expect(client.messageCalls, 1);
      expect(controller.forwardToken, isNull);
    });

    testWidgets('keeps the zoom lock on the same photo when newer photos are '
        'added in front, and drops it on another photo', (tester) async {
      final client = _FakeClient(
        context: _sevenPhotosContext(end: 'newer-1'),
        newerPages: [
          GetRoomEventsResponse(
            chunk: [_image(7), _image(8)],
            start: 'newer-1',
            end: null,
          ),
        ],
      );
      final controller = await _openViewer(tester, opened: 6, client: client);
      controller.onImageZoomChanged(true);

      await controller.loadMore(Direction.f);
      await tester.pump();

      expect(controller.currentPage.value, 2);
      expect(controller.scrollPhysics, isA<NeverScrollableScrollPhysics>());

      controller.pageController.jumpToPage(3);
      await tester.pump();

      expect(controller.scrollPhysics, isNull);
    });

    testWidgets('keeps the zoom lock when the photo moves past the end of the '
        'old list', (tester) async {
      final client = _FakeClient(
        context: _sevenPhotosContext(end: 'newer-1'),
        newerPages: [
          GetRoomEventsResponse(
            chunk: [for (var i = 7; i < 17; i++) _image(i)],
            start: 'newer-1',
            end: null,
          ),
        ],
      );
      final controller = await _openViewer(tester, opened: 6, client: client);
      controller.onImageZoomChanged(true);

      await controller.loadMore(Direction.f);
      await tester.pumpAndSettle();

      expect(find.text('photo6'), findsOneWidget);
      expect(controller.currentPage.value, 10);
      expect(controller.scrollPhysics, isA<NeverScrollableScrollPhysics>());
    });
  });
}
