import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/thread/sources/thread_room_source.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/pages/chat/thread/thread_timeline_controller.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_events.dart';

import '../../../domain/model/room/room_extension_test.mocks.dart';

const _roomId = '!room:example.com';
const _rootId = r'$root';
const _thread = ThreadRef(_roomId, _rootId);

final _provider = threadTimelineControllerProvider(_thread);

class _ThreadRoom implements ThreadRoomSource {
  final Completer<Event?> root = Completer();
  final StreamController<Event> sentRedactions = StreamController.broadcast();
  final StreamController<String> sentSessionKeys = StreamController.broadcast();
  final Map<String, Event> decryptable = {};
  final List<String> decryptAsked = [];

  bool get isListened =>
      sentRedactions.hasListener || sentSessionKeys.hasListener;

  @override
  Future<Event?> loadRoot() => root.future;

  @override
  Stream<Event> get redactions => sentRedactions.stream;

  @override
  Stream<String> get sessionKeys => sentSessionKeys.stream;

  @override
  Future<Event?> decrypt(Event reply) async {
    decryptAsked.add(reply.eventId);
    return decryptable[reply.eventId];
  }
}

class _Pages {
  final List<String?> asked = [];
  final List<Completer<ThreadPage>> _pending = [];

  Future<ThreadPage> fetch(String? from) {
    asked.add(from);
    final page = Completer<ThreadPage>();
    _pending.add(page);
    return page.future;
  }

  void answer(List<Event> newestFirst, {String? nextBatch}) => _pending
      .removeAt(0)
      .complete((events: newestFirst, nextBatch: nextBatch));

  void fail() => _pending.removeAt(0).completeError(Exception('offline'));
}

void main() {
  late MockRoom room;
  late ProviderContainer container;
  late _ThreadRoom threadRoom;
  late _Pages pages;
  late List<Event> live;
  late List<Event> addedToTimeline;
  late int notifications;

  DateTime at(int minute) => DateTime.utc(2026, 11, 27, 10, minute);

  Event rootEvent() => Event(
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'the root'},
    eventId: _rootId,
    senderId: '@alice:example.com',
    originServerTs: at(0),
    room: room,
  );

  Map<String, Object?> threadRelation() => {
    'rel_type': RelationshipTypes.thread,
    'event_id': _rootId,
    'is_falling_back': true,
  };

  Event reply(String eventId, int minute) => Event(
    type: EventTypes.Message,
    content: {
      'msgtype': 'm.text',
      'body': 'reply $eventId',
      'm.relates_to': threadRelation(),
    },
    eventId: eventId,
    senderId: '@bob:example.com',
    originServerTs: at(minute),
    room: room,
  );

  Event encryptedReply(String eventId, int minute, {required String session}) =>
      Event(
        type: EventTypes.Encrypted,
        content: {
          'algorithm': 'm.megolm.v1.aes-sha2',
          'ciphertext': 'AwgAEnACgAkLmt6qF84IK',
          'session_id': session,
          'm.relates_to': threadRelation(),
        },
        eventId: eventId,
        senderId: '@bob:example.com',
        originServerTs: at(minute),
        room: room,
      );

  Event redaction({required String redacts}) => Event(
    type: EventTypes.Redaction,
    content: const {},
    eventId: r'$redaction',
    senderId: '@bob:example.com',
    originServerTs: at(50),
    redacts: redacts,
    room: room,
  );

  ThreadTimelineController controller() => container.read(_provider.notifier);

  ThreadEventsView view() => container.read(_provider);

  List<String> shownIds() => view().events.map((e) => e.eventId).toList();

  Future<void> open(_ThreadRoom source, _Pages pagesOf) => controller().open(
    source,
    fetchPage: pagesOf.fetch,
    liveEvents: () => live,
    addToTimeline: addedToTimeline.add,
  );

  setUp(() {
    room = MockRoom();
    when(room.id).thenReturn(_roomId);
    container = ProviderContainer.test(retry: (_, _) => null);
    notifications = 0;
    container.listen(_provider, (_, _) => notifications++);
    threadRoom = _ThreadRoom();
    pages = _Pages();
    live = [];
    addedToTimeline = [];
  });

  test('shows nothing before the thread is opened', () {
    expect(view(), ThreadEvents.none);
  });

  group('opening the thread of the root', () {
    test('shows the root while its first page loads', () async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();

      expect(shownIds(), [_rootId]);
      expect(view().isLoading, isTrue);
      expect(pages.asked, [null]);

      pages.answer([]);
      await opening;
    });

    test('shows the replies of the first page newest first, then the root, '
        'once it arrived', () async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages.answer([reply(r'$r2', 2), reply(r'$r1', 1)], nextBatch: 'next');
      await opening;

      expect(shownIds(), [r'$r2', r'$r1', _rootId]);
      expect(view().isLoading, isFalse);
      expect(view().canLoadMore, isTrue);
      expect(view().lastError, isNull);
    });

    test(
      'prefers the root of the live timeline over the one it loaded',
      () async {
        final liveRoot = rootEvent();
        live = [liveRoot];
        final opening = open(threadRoom, pages);
        threadRoom.root.complete(rootEvent());
        await pumpEventQueue();
        pages.answer([]);
        await opening;

        expect(view().events.single, same(liveRoot));
      },
    );

    test('shows the replies without a root when the root cannot be '
        'loaded', () async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(null);
      await pumpEventQueue();
      pages.answer([reply(r'$r1', 1)]);
      await opening;

      expect(shownIds(), [r'$r1']);
    });

    test('keeps the failure of the first page', () async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages.fail();
      await opening;

      expect(view().lastError, isA<Exception>());
      expect(view().isLoading, isFalse);
    });

    test('a second opening supersedes the first one still loading its '
        'root', () async {
      final firstRoom = _ThreadRoom();
      final firstPages = _Pages();
      final first = open(firstRoom, firstPages);
      final second = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      firstRoom.root.complete(rootEvent());
      await first;
      pages.answer([reply(r'$r1', 1)]);
      await second;

      expect(firstPages.asked, isEmpty);
      expect(firstRoom.isListened, isFalse);
      expect(shownIds(), [r'$r1', _rootId]);
    });

    test('opening again replaces the thread opened before and stops '
        'listening to its room', () async {
      final firstRoom = _ThreadRoom();
      final firstPages = _Pages();
      final first = open(firstRoom, firstPages);
      firstRoom.root.complete(rootEvent());
      await pumpEventQueue();
      firstPages.answer([reply(r'$old', 1)]);
      await first;
      expect(firstRoom.isListened, isTrue);

      final second = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages.answer([reply(r'$r2', 2)]);
      await second;

      expect(firstRoom.isListened, isFalse);
      expect(threadRoom.isListened, isTrue);
      expect(shownIds(), [r'$r2', _rootId]);
    });
  });

  group('once open', () {
    Future<void> opened(List<Event> firstPage) async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages.answer(firstPage);
      await opening;
    }

    test('adds a reply of the live timeline when it syncs', () async {
      await opened([reply(r'$r1', 1)]);
      final before = notifications;

      live = [reply(r'$r2', 2)];
      controller().syncLive();

      expect(shownIds(), [r'$r2', r'$r1', _rootId]);
      expect(notifications, before + 1);
    });

    test('does not notify a sync that changes nothing', () async {
      await opened([reply(r'$r1', 1)]);
      final before = notifications;

      controller().syncLive();

      expect(notifications, before);
    });

    test('loads the next page and shows it loading meanwhile', () async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages.answer([reply(r'$r2', 2)], nextBatch: 'next');
      await opening;

      final loading = controller().loadMore();
      expect(view().isLoading, isTrue);
      expect(pages.asked, [null, 'next']);
      pages.answer([reply(r'$r1', 1)]);
      await loading;

      expect(shownIds(), [r'$r2', r'$r1', _rootId]);
      expect(view().canLoadMore, isFalse);
    });

    test('shows deleted a page reply whose deletion arrives live', () async {
      await opened([reply(r'$r1', 1)]);

      threadRoom.sentRedactions.add(redaction(redacts: r'$r1'));
      await pumpEventQueue();

      expect(view().events.first.redacted, isTrue);
    });

    test('decrypts the page replies of a session key that arrives, and hands '
        'them to the room timeline', () async {
      final decrypted = reply(r'$r1', 1);
      threadRoom.decryptable[r'$r1'] = decrypted;
      await opened([
        encryptedReply(r'$r2', 2, session: 'other'),
        encryptedReply(r'$r1', 1, session: 'late'),
      ]);

      threadRoom.sentSessionKeys.add('late');
      await pumpEventQueue();

      expect(threadRoom.decryptAsked, [r'$r1']);
      expect(view().events[1], same(decrypted));
      expect(addedToTimeline, [decrypted]);
    });

    test('keeps a page reply that still cannot be decrypted', () async {
      final encrypted = encryptedReply(r'$r1', 1, session: 'late');
      await opened([encrypted]);
      final before = notifications;

      threadRoom.sentSessionKeys.add('late');
      await pumpEventQueue();

      expect(view().events.first, same(encrypted));
      expect(addedToTimeline, isEmpty);
      expect(notifications, before);
    });
  });

  group('closed', () {
    test('while its root loads, asks no page and listens to nothing', () async {
      final opening = open(threadRoom, pages);
      container.dispose();

      threadRoom.root.complete(rootEvent());
      await opening;

      expect(pages.asked, isEmpty);
      expect(threadRoom.isListened, isFalse);
    });

    test('while its first page loads, stops listening and takes no late '
        'page', () async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      expect(threadRoom.isListened, isTrue);

      container.dispose();
      expect(threadRoom.isListened, isFalse);
      pages.answer([reply(r'$r1', 1)]);
      await opening;
    });

    test('while a next page loads, ends that load without an error', () async {
      final opening = open(threadRoom, pages);
      threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages.answer([reply(r'$r2', 2)], nextBatch: 'next');
      await opening;
      final loading = controller().loadMore();

      container.dispose();
      pages.answer([reply(r'$r1', 1)]);

      await expectLater(loading, completes);
    });

    test(
      'while it decrypts, hands nothing more to the room timeline',
      () async {
        final decryption = Completer<Event?>();
        final source = _DecryptingLater(decryption);
        final opening = open(source, pages);
        source.root.complete(rootEvent());
        await pumpEventQueue();
        pages.answer([encryptedReply(r'$r1', 1, session: 'late')]);
        await opening;

        source.sentSessionKeys.add('late');
        await pumpEventQueue();
        container.dispose();
        decryption.complete(reply(r'$r1', 1));
        await pumpEventQueue();

        expect(addedToTimeline, isEmpty);
      },
    );
  });
}

class _DecryptingLater extends _ThreadRoom {
  _DecryptingLater(this._decryption);

  final Completer<Event?> _decryption;

  @override
  Future<Event?> decrypt(Event reply) => _decryption.future;
}
