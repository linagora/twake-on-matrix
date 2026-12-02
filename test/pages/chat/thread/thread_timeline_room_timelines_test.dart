import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/thread/entities/thread_replies_page.dart';
import 'package:twake_chat/domain/thread/repositories/thread_repository.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.provider.dart';
import 'package:twake_chat/pages/chat/thread/thread_timeline_controller.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import 'thread_timeline_room_timelines_test.mocks.dart';

const _roomId = '!room:example.com';
const _rootId = r'$root';
const _thread = ThreadRef(_roomId, _rootId);

final _provider = threadTimelineControllerProvider(_thread);

class _Stream<T> implements CachedStreamController<T> {
  final _source = StreamController<T>.broadcast();
  var listeners = 0;

  @override
  Stream<T> get stream {
    StreamSubscription<T>? forwarded;
    late final StreamController<T> listened;
    listened = StreamController<T>(
      onListen: () {
        listeners++;
        forwarded = _source.stream.listen(listened.add);
      },
      onCancel: () {
        listeners--;
        return forwarded?.cancel();
      },
    );
    return listened.stream;
  }

  @override
  T? get value => null;

  @override
  Object? get lastError => null;

  @override
  void add(T value) => _source.add(value);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _source.addError(error, stackTrace);

  @override
  Future close() => _source.close();

  @override
  bool get isClosed => _source.isClosed;
}

class _Pages implements ThreadRepository<Event> {
  final List<Completer<ThreadRepliesPage<Event>>> _pending = [];

  @override
  Future<ThreadRepliesPage<Event>> getReplies(
    String roomId,
    ThreadRepliesRequest request,
  ) {
    final page = Completer<ThreadRepliesPage<Event>>();
    _pending.add(page);
    return page.future;
  }

  void answer(List<Event> newestFirst) =>
      _pending.removeAt(0).complete(ThreadRepliesPage(replies: newestFirst));
}

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<Room>()])
void main() {
  late MockClient client;
  late MockRoom room;
  late _Stream<Event> timelineEvents;
  late _Pages pages;
  late ProviderContainer container;

  Event rootEvent() => Event(
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'the root'},
    eventId: _rootId,
    senderId: '@alice:example.com',
    originServerTs: DateTime.utc(2026, 11, 30, 10),
    room: room,
  );

  Event sentReply({required String eventId, required EventStatus status}) =>
      Event(
        type: EventTypes.Message,
        content: {
          'msgtype': 'm.text',
          'body': 'my reply',
          'm.relates_to': {
            'rel_type': RelationshipTypes.thread,
            'event_id': _rootId,
            'is_falling_back': true,
          },
        },
        eventId: eventId,
        senderId: '@me:example.com',
        originServerTs: DateTime.utc(2026, 11, 30, 11),
        unsigned: {'transaction_id': 'txn1'},
        status: status,
        room: room,
      );

  List<String> shownIds() =>
      container.read(_provider).events.map((e) => e.eventId).toList();

  setUp(() {
    client = MockClient();
    room = MockRoom();
    timelineEvents = _Stream<Event>();
    pages = _Pages();
    when(client.getRoomById(_roomId)).thenReturn(room);
    when(client.onTimelineEvent).thenReturn(timelineEvents);
    when(client.onHistoryEvent).thenReturn(_Stream<Event>());
    when(client.onSync).thenReturn(_Stream<SyncUpdate>());
    when(client.onCancelSendEvent).thenReturn(_Stream<String>());
    when(room.id).thenReturn(_roomId);
    when(room.client).thenReturn(client);
    when(room.onSessionKeyReceived).thenReturn(_Stream<String>());
    when(room.getEventById(_rootId)).thenAnswer((_) async => rootEvent());
    when(room.getTimeline(onUpdate: anyNamed('onUpdate'))).thenAnswer(
      (invocation) async => Timeline(
        room: room,
        chunk: TimelineChunk(events: []),
        onUpdate: invocation.namedArguments[#onUpdate] as void Function()?,
      ),
    );
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWithValue(client),
        getThreadRepliesUseCaseProvider(
          client,
        ).overrideWithValue(GetThreadRepliesUseCase(pages)),
      ],
    );
  });

  Future<void> threadOpened() async {
    container.listen(_provider, (_, _) {});
    await pumpEventQueue();
    pages.answer([]);
    await untilOpened(container);
    await pumpEventQueue();
  }

  test(
    'a reply being sent shows once, then once under the id the server '
    'gave it, in the thread and in the room timeline of the screen',
    () async {
      final roomTimeline = Timeline(
        room: room,
        chunk: TimelineChunk(events: []),
      );
      await threadOpened();

      timelineEvents.add(
        sentReply(eventId: 'txn1', status: EventStatus.sending),
      );
      await pumpEventQueue();
      expect(shownIds(), ['txn1', _rootId]);

      timelineEvents.add(
        sentReply(eventId: r'$sent', status: EventStatus.synced),
      );
      await pumpEventQueue();

      expect(shownIds(), [r'$sent', _rootId]);
      expect(container.read(_provider).events.first.status, EventStatus.synced);
      expect(roomTimeline.events.map((e) => e.eventId), [r'$sent']);
      roomTimeline.cancelSubscriptions();
    },
  );

  test('closing the thread closes its own timeline and its redactions, and '
      'leaves the room timeline of the screen open', () async {
    final roomTimeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    );
    await threadOpened();
    expect(timelineEvents.listeners, 3);

    container.dispose();
    await pumpEventQueue();

    expect(timelineEvents.listeners, 1);
    roomTimeline.cancelSubscriptions();
    await pumpEventQueue();
    expect(timelineEvents.listeners, 0);
  });

  test('shows the replies when the room fails to load the root', () async {
    when(
      room.getEventById(_rootId),
    ).thenAnswer((_) async => throw Exception('offline'));
    container.listen(_provider, (_, _) {});
    await pumpEventQueue();
    pages.answer([sentReply(eventId: r'$r1', status: EventStatus.synced)]);
    await untilOpened(container);

    expect(shownIds(), [r'$r1']);
  });
}

Future<void> untilOpened(ProviderContainer container) async {
  while (!container.read(_provider).isOpened) {
    await pumpEventQueue();
  }
}
