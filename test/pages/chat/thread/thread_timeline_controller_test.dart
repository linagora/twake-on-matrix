import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/thread/datasources/thread_room_source.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_room_source.provider.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/thread/entities/thread_replies_page.dart';
import 'package:twake_chat/domain/thread/repositories/thread_repository.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.provider.dart';
import 'package:twake_chat/pages/chat/thread/thread_timeline_controller.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_events.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

import '../../../domain/model/room/room_extension_test.mocks.dart';
import '../../../providers/fake_active_account.dart';

const _roomId = '!room:example.com';
const _rootId = r'$root';
const _thread = ThreadRef(_roomId, _rootId);

final _provider = threadTimelineControllerProvider(_thread);

class _ThreadRoom implements ThreadRoomSource {
  final Completer<Event?> root = Completer();
  final StreamController<List<Event>> sentLive = StreamController.broadcast();
  final StreamController<Event> sentRedactions = StreamController.broadcast();
  final StreamController<String> sentSessionKeys = StreamController.broadcast();
  final Map<String, Event> decryptable = {};
  final List<String> decryptAsked = [];

  bool get isListened =>
      sentLive.hasListener ||
      sentRedactions.hasListener ||
      sentSessionKeys.hasListener;

  @override
  Future<Event?> loadRoot() => root.future;

  @override
  Stream<List<Event>> get liveEvents => sentLive.stream;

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

class _DecryptingLater extends _ThreadRoom {
  _DecryptingLater(this._decryption);

  final Completer<Event?> _decryption;

  @override
  Future<Event?> decrypt(Event reply) {
    decryptAsked.add(reply.eventId);
    return _decryption.future;
  }
}

class _DecryptingEach extends _ThreadRoom {
  final Map<String, Completer<Event?>> decryptions = {};

  @override
  Future<Event?> decrypt(Event reply) {
    decryptAsked.add(reply.eventId);
    return (decryptions[reply.eventId] ??= Completer()).future;
  }
}

class _Pages implements ThreadRepository<Event> {
  final List<String?> asked = [];
  final List<(String, String)> threadsAsked = [];
  final List<Completer<ThreadRepliesPage<Event>>> _pending = [];

  @override
  Future<ThreadRepliesPage<Event>> getReplies(
    String roomId,
    ThreadRepliesRequest request,
  ) {
    asked.add(request.from);
    threadsAsked.add((roomId, request.rootEventId));
    final page = Completer<ThreadRepliesPage<Event>>();
    _pending.add(page);
    return page.future;
  }

  void answer(List<Event> newestFirst, {String? nextBatch}) => _pending
      .removeAt(0)
      .complete(ThreadRepliesPage(replies: newestFirst, nextBatch: nextBatch));

  void fail() => _pending.removeAt(0).completeError(Exception('offline'));
}

class _ThreadCounters extends Fake implements ThreadUnreadStore {
  final List<String> remembered = [];

  @override
  void rememberThreadReply(Event reply) => remembered.add(reply.eventId);
}

class _Account extends Fake implements Client, ThreadUnreadStoreOwner {
  _Account(this.room) {
    when(room.id).thenReturn(_roomId);
  }

  final MockRoom room;
  final pages = _Pages();
  final List<_ThreadRoom> threadRooms = [_ThreadRoom()];
  var _built = 0;

  @override
  final _ThreadCounters threadUnread = _ThreadCounters();

  _ThreadRoom get threadRoom => threadRooms.first;

  _ThreadRoom nextThreadRoom() => threadRooms[_built++];

  Override get pagesOverride => getThreadRepliesUseCaseProvider(
    this,
  ).overrideWithValue(GetThreadRepliesUseCase(pages));
}

ProviderContainer _containerOf(List<_Account> accounts) {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      activeMatrixClientProvider.overrideWith(
        (ref) => ref.watch(fakeActiveAccountProvider),
      ),
      threadRoomSourceProvider(_thread).overrideWith(
        (ref) => (ref.watch(matrixClientProvider) as _Account).nextThreadRoom(),
      ),
      for (final account in accounts) account.pagesOverride,
    ],
  );
  container.read(fakeActiveAccountProvider.notifier).set(accounts.first);
  return container;
}

DateTime _at(int minute) => DateTime.utc(2026, 11, 27, 10, minute);

Map<String, Object?> _threadRelation() => {
  'rel_type': RelationshipTypes.thread,
  'event_id': _rootId,
  'is_falling_back': true,
};

void main() {
  late _Account account;
  late ProviderContainer container;
  late int notifications;

  Event rootEvent([Room? room]) => Event(
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'the root'},
    eventId: _rootId,
    senderId: '@alice:example.com',
    originServerTs: _at(0),
    room: room ?? account.room,
  );

  Event reply(String eventId, int minute, [Room? room]) => Event(
    type: EventTypes.Message,
    content: {
      'msgtype': 'm.text',
      'body': 'reply $eventId',
      'm.relates_to': _threadRelation(),
    },
    eventId: eventId,
    senderId: '@bob:example.com',
    originServerTs: _at(minute),
    room: room ?? account.room,
  );

  Event reaction(String eventId, {required String to}) => Event(
    type: EventTypes.Reaction,
    content: {
      'm.relates_to': {
        'rel_type': RelationshipTypes.reaction,
        'event_id': to,
        'key': '👍',
      },
    },
    eventId: eventId,
    senderId: '@alice:example.com',
    originServerTs: _at(40),
    room: account.room,
  );

  Event encryptedReply(String eventId, int minute, {required String session}) =>
      Event(
        type: EventTypes.Encrypted,
        content: {
          'algorithm': 'm.megolm.v1.aes-sha2',
          'ciphertext': 'AwgAEnACgAkLmt6qF84IK',
          'session_id': session,
          'm.relates_to': _threadRelation(),
        },
        eventId: eventId,
        senderId: '@bob:example.com',
        originServerTs: _at(minute),
        room: account.room,
      );

  Event redaction({required String redacts}) => Event(
    type: EventTypes.Redaction,
    content: const {},
    eventId: r'$redaction',
    senderId: '@bob:example.com',
    originServerTs: _at(50),
    redacts: redacts,
    room: account.room,
  );

  ThreadTimelineController controller() => container.read(_provider.notifier);

  ThreadTimelineState view() => container.read(_provider);

  List<String> shownIds() => view().events.map((e) => e.eventId).toList();

  _ThreadRoom threadRoom() => account.threadRoom;

  _Pages pages() => account.pages;

  void open() => container.listen(_provider, (_, _) => notifications++);

  setUp(() {
    account = _Account(MockRoom());
    container = _containerOf([account]);
    notifications = 0;
  });

  test('shows nothing while its root loads', () {
    open();

    expect(view(), ThreadEvents.none);
  });

  group('opening the thread of the root', () {
    test('shows the root while its first page loads', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();

      expect(shownIds(), [_rootId]);
      expect(view().isLoading, isTrue);
      expect(pages().asked, [null]);

      pages().answer([]);
      await controller().ready;
    });

    test('asks the pages of its own thread in its room', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();

      expect(pages().threadsAsked, [(_roomId, _rootId)]);
    });

    test('shows the replies of the first page newest first, then the root, '
        'once it arrived', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reply(r'$r2', 2), reply(r'$r1', 1)], nextBatch: 'next');
      await controller().ready;

      expect(shownIds(), [r'$r2', r'$r1', _rootId]);
      expect(view().isLoading, isFalse);
      expect(view().canLoadMore, isTrue);
      expect(view().lastError, isNull);
    });

    test(
      'prefers the root of the live timeline over the one it loaded',
      () async {
        final liveRoot = rootEvent();
        open();
        threadRoom().root.complete(rootEvent());
        await pumpEventQueue();
        pages().answer([]);
        await controller().ready;

        threadRoom().sentLive.add([liveRoot]);
        await pumpEventQueue();

        expect(view().events.single, same(liveRoot));
      },
    );

    test('shows the replies without a root when the root cannot be '
        'loaded', () async {
      open();
      threadRoom().root.complete(null);
      await pumpEventQueue();
      pages().answer([reply(r'$r1', 1)]);
      await controller().ready;

      expect(shownIds(), [r'$r1']);
    });

    test('shows a live reply that arrives while the first page loads, then '
        'the page under it, each reply once', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();

      threadRoom().sentLive.add([reply(r'$r2', 2)]);
      await pumpEventQueue();
      expect(shownIds(), [r'$r2', _rootId]);
      expect(view().isLoading, isTrue);

      pages().answer([reply(r'$r2', 2), reply(r'$r1', 1)]);
      await controller().ready;

      expect(shownIds(), [r'$r2', r'$r1', _rootId]);
      expect(view().isLoading, isFalse);
    });

    test('keeps the failure of the first page', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      pages().fail();
      await controller().ready;

      expect(view().lastError, isA<Exception>());
      expect(view().isLoading, isFalse);
    });

    test('remembers the replies of its pages in the thread counters of the '
        'account', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reaction(r'$like', to: r'$r1'), reply(r'$r1', 1)]);
      await controller().ready;

      expect(account.threadUnread.remembered, [r'$r1']);
    });

    test('a rebuild supersedes the opening still loading its root', () async {
      final firstRoom = _ThreadRoom();
      account.threadRooms.insert(0, firstRoom);
      open();
      container.invalidate(threadRoomSourceProvider(_thread));
      view();
      final secondRoom = account.threadRooms[1];
      secondRoom.root.complete(rootEvent());
      await pumpEventQueue();
      firstRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reply(r'$r1', 1)]);
      await controller().ready;

      expect(pages().asked, [null]);
      expect(firstRoom.isListened, isFalse);
      expect(secondRoom.isListened, isTrue);
      expect(shownIds(), [r'$r1', _rootId]);
    });

    test('a rebuild replaces the thread opened before and stops listening to '
        'its room', () async {
      final firstRoom = _ThreadRoom();
      account.threadRooms.insert(0, firstRoom);
      open();
      firstRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reply(r'$old', 1)]);
      await controller().ready;
      expect(firstRoom.isListened, isTrue);

      container.invalidate(threadRoomSourceProvider(_thread));
      view();
      final secondRoom = account.threadRooms[1];
      secondRoom.root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reply(r'$r2', 2)]);
      await pumpEventQueue();

      expect(firstRoom.isListened, isFalse);
      expect(secondRoom.isListened, isTrue);
      expect(shownIds(), [r'$r2', _rootId]);
    });
  });

  group('once open', () {
    Future<void> opened(List<Event> firstPage) async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer(firstPage);
      await controller().ready;
    }

    test('keeps showing live replies to the older screen of a thread when a '
        'newer screen of the same thread closes', () async {
      final olderScreen = container.listen(_provider, (_, _) {});
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reply(r'$r1', 1)]);
      await controller().ready;
      final newerScreen = container.listen(_provider, (_, _) {});

      newerScreen.close();
      await pumpEventQueue();
      threadRoom().sentLive.add([reply(r'$r2', 2)]);
      await pumpEventQueue();

      expect(olderScreen.read().events.map((e) => e.eventId), [
        r'$r2',
        r'$r1',
        _rootId,
      ]);
      expect(threadRoom().isListened, isTrue);
    });

    test('adds a reply of the live timeline', () async {
      await opened([reply(r'$r1', 1)]);

      threadRoom().sentLive.add([reply(r'$r2', 2)]);
      await pumpEventQueue();

      expect(shownIds(), [r'$r2', r'$r1', _rootId]);
    });

    test('redraws the chat screen once for a live reply, the screen reading '
        'the thread on each redraw', () async {
      await opened([reply(r'$r1', 1)]);
      final firstLive = reply(r'$r2', 2);
      threadRoom().sentLive.add([firstLive]);
      await pumpEventQueue();
      var redraws = 0;
      container.listen(_provider, (_, _) {
        redraws++;
        view();
      });

      threadRoom().sentLive.add([reply(r'$r3', 3), firstLive]);
      await pumpEventQueue();

      expect(redraws, 1);
      expect(shownIds(), [r'$r3', r'$r2', r'$r1', _rootId]);
    });

    test('does not notify a live update that changes nothing', () async {
      await opened([reply(r'$r1', 1)]);
      threadRoom().sentLive.add([]);
      await pumpEventQueue();
      final before = notifications;

      threadRoom().sentLive.add([]);
      await pumpEventQueue();

      expect(notifications, before);
    });

    test('loads the next page and shows it loading meanwhile', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reply(r'$r2', 2)], nextBatch: 'next');
      await controller().ready;

      final loading = controller().loadMore();
      expect(view().isLoading, isTrue);
      expect(pages().asked, [null, 'next']);
      pages().answer([reply(r'$r1', 1)]);
      await loading;

      expect(shownIds(), [r'$r2', r'$r1', _rootId]);
      expect(view().canLoadMore, isFalse);
    });

    test('gives the reactions of its pages to the room timeline', () async {
      final like = reaction(r'$like', to: r'$r1');
      await opened([like, reply(r'$r1', 1)]);

      expect(view().relations, [like]);
      expect(shownIds(), [r'$r1', _rootId]);
    });

    test('shows deleted a page reply whose deletion arrives live', () async {
      await opened([reply(r'$r1', 1)]);

      threadRoom().sentRedactions.add(redaction(redacts: r'$r1'));
      await pumpEventQueue();

      expect(view().events.first.redacted, isTrue);
    });

    test('decrypts the page replies of a session key that arrives, and gives '
        'them to the room timeline', () async {
      final decrypted = reply(r'$r1', 1);
      threadRoom().decryptable[r'$r1'] = decrypted;
      await opened([
        encryptedReply(r'$r2', 2, session: 'other'),
        encryptedReply(r'$r1', 1, session: 'late'),
      ]);

      threadRoom().sentSessionKeys.add('late');
      await pumpEventQueue();

      expect(threadRoom().decryptAsked, [r'$r1']);
      expect(view().events[1], same(decrypted));
      expect(view().relations, [decrypted]);
    });

    test('decrypts the replies of a session key that arrives while another '
        'session decrypts', () async {
      final source = _DecryptingEach();
      account.threadRooms[0] = source;
      await opened([
        encryptedReply(r'$r2', 2, session: 'second'),
        encryptedReply(r'$r1', 1, session: 'first'),
      ]);

      source.sentSessionKeys.add('first');
      await pumpEventQueue();
      source.sentSessionKeys.add('second');
      await pumpEventQueue();
      expect(source.decryptAsked, [r'$r1', r'$r2']);
      final second = reply(r'$r2', 2);
      final first = reply(r'$r1', 1);
      source.decryptions[r'$r2']!.complete(second);
      await pumpEventQueue();
      source.decryptions[r'$r1']!.complete(first);
      await pumpEventQueue();

      expect(view().events, [same(second), same(first), isA<Event>()]);
      expect(view().relations, containsAll([second, first]));
    });

    test('shows a reply once when its session key arrives again during its '
        'decryption', () async {
      final source = _DecryptingEach();
      account.threadRooms[0] = source;
      await opened([encryptedReply(r'$r1', 1, session: 'late')]);

      source.sentSessionKeys.add('late');
      await pumpEventQueue();
      source.sentSessionKeys.add('late');
      await pumpEventQueue();
      final decrypted = reply(r'$r1', 1);
      source.decryptions[r'$r1']!.complete(decrypted);
      await pumpEventQueue();

      expect(shownIds(), [r'$r1', _rootId]);
      expect(view().events.first, same(decrypted));
    });

    test('keeps a page reply that still cannot be decrypted', () async {
      final encrypted = encryptedReply(r'$r1', 1, session: 'late');
      await opened([encrypted]);
      final before = notifications;

      threadRoom().sentSessionKeys.add('late');
      await pumpEventQueue();

      expect(view().events.first, same(encrypted));
      expect(view().relations, isEmpty);
      expect(notifications, before);
    });
  });

  group('closed', () {
    test('while its root loads, asks no page and listens to nothing', () async {
      open();
      final ready = controller().ready;
      container.dispose();

      threadRoom().root.complete(rootEvent());
      await ready;
      await pumpEventQueue();

      expect(pages().asked, isEmpty);
      expect(threadRoom().isListened, isFalse);
    });

    test('while its first page loads, stops listening and lets the screen '
        'waiting for it go on', () async {
      open();
      final ready = controller().ready;
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      expect(threadRoom().isListened, isTrue);

      container.dispose();

      expect(threadRoom().isListened, isFalse);
      await expectLater(ready, completes);
    });

    test('while its first page loads, takes no reply of the late page in the '
        'thread counters', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();

      container.dispose();
      pages().answer([reply(r'$r1', 1)]);
      await pumpEventQueue();

      expect(account.threadUnread.remembered, isEmpty);
    });

    test('while a next page loads, ends that load without an error', () async {
      open();
      threadRoom().root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([reply(r'$r2', 2)], nextBatch: 'next');
      await controller().ready;
      final loading = controller().loadMore();

      container.dispose();
      pages().answer([reply(r'$r1', 1)]);

      await expectLater(loading, completes);
    });

    test('while it decrypts, decrypts no other reply', () async {
      final decryption = Completer<Event?>();
      final source = _DecryptingLater(decryption);
      account.threadRooms[0] = source;
      open();
      source.root.complete(rootEvent());
      await pumpEventQueue();
      pages().answer([
        encryptedReply(r'$r2', 2, session: 'late'),
        encryptedReply(r'$r1', 1, session: 'late'),
      ]);
      await controller().ready;

      source.sentSessionKeys.add('late');
      await pumpEventQueue();
      container.dispose();
      decryption.complete(reply(r'$r2', 2));
      await pumpEventQueue();

      expect(source.decryptAsked, [r'$r2']);
    });
  });

  group('switching the active account', () {
    late _Account secondAccount;

    setUp(() {
      secondAccount = _Account(MockRoom());
      container = _containerOf([account, secondAccount]);
    });

    void switchAccount() =>
        container.read(fakeActiveAccountProvider.notifier).set(secondAccount);

    test('shows none of the replies of the first account once the second '
        'account is active', () async {
      open();
      account.threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      account.pages.answer([reply(r'$r1', 1)], nextBatch: 'next');
      await controller().ready;
      expect(shownIds(), [r'$r1', _rootId]);

      switchAccount();
      await pumpEventQueue();

      expect(view().events, isEmpty);
      expect(account.threadRoom.isListened, isFalse);
      expect(secondAccount.threadRoom.isListened, isFalse);
    });

    test('takes no page of the first account that arrives after the '
        'switch', () async {
      open();
      account.threadRoom.root.complete(rootEvent());
      await pumpEventQueue();

      switchAccount();
      await pumpEventQueue();
      account.pages.answer([reply(r'$r1', 1)]);
      await pumpEventQueue();
      expect(view().events, isEmpty);
      expect(account.threadUnread.remembered, isEmpty);

      secondAccount.threadRoom.root.complete(rootEvent(secondAccount.room));
      await pumpEventQueue();
      secondAccount.pages.answer([reply(r'$r2', 2, secondAccount.room)]);
      await pumpEventQueue();

      expect(shownIds(), [r'$r2', _rootId]);
      expect(view().events.every((e) => e.room == secondAccount.room), isTrue);
    });

    test('opens nothing with a root of the first account that arrives after '
        'the switch', () async {
      open();
      switchAccount();
      await pumpEventQueue();

      account.threadRoom.root.complete(rootEvent());
      await pumpEventQueue();

      expect(account.pages.asked, isEmpty);
      expect(account.threadRoom.isListened, isFalse);
      expect(view().events, isEmpty);
    });

    test('scrolling back after the switch fetches with the second account '
        'only', () async {
      open();
      account.threadRoom.root.complete(rootEvent());
      await pumpEventQueue();
      account.pages.answer([reply(r'$r1', 1)], nextBatch: 'next');
      await controller().ready;

      switchAccount();
      await pumpEventQueue();
      secondAccount.threadRoom.root.complete(rootEvent(secondAccount.room));
      await pumpEventQueue();
      secondAccount.pages.answer([
        reply(r'$r2', 2, secondAccount.room),
      ], nextBatch: 'second');
      await pumpEventQueue();
      unawaited(controller().loadMore());

      expect(account.pages.asked, [null]);
      expect(secondAccount.pages.asked, [null, 'second']);
    });
  });
}
