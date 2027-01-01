import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_datasource.provider.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_mentions_datasource.provider.dart';
import 'package:twake_chat/data/datasource_impl/spaces/space_datasource.provider.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/model/thread/thread_unread_state.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';

import '../../domain/usecase/room/send_text_message_interactor_test.mocks.dart'
    show MockClient;
import '../../providers/fake_active_account.dart';
import 'thread_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool flagBefore;

  setUp(() {
    flagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() => AppConfig.threadsEnabled = flagBefore);

  group('threadUnreadStoreProvider', _bridgeTests);
  group('the room list, through the providers', _roomListTests);
  group('the activity, through the providers', _activityTests);
}

const _roomId = '!room:example.com';
const _thread = ThreadRef(_roomId, r'$root');

ProviderContainer _container([List<Override> overrides = const []]) =>
    ProviderContainer.test(retry: (_, _) => null, overrides: overrides);

RecordingThreadClient _account(String name) {
  final client = RecordingThreadClient();
  when(client.clientName).thenReturn(name);
  when(client.userID).thenReturn('@$name:example.com');
  when(client.roomsLoading).thenAnswer((_) async {});
  when(client.onSync).thenReturn(CachedStreamController<SyncUpdate>());
  return client;
}

void _bridgeTests() {
  test('gives the store the client holds, the one its rooms count from', () {
    final account = _account('account-a');
    final container = _container();

    final store = container.read(threadUnreadStoreProvider(account));
    account.threadUnread
      ..markFollowed(_thread)
      ..apply(
        const SyncThreadUpdate(
          counts: {
            _roomId: {r'$root': (notificationCount: 2, highlightCount: 0)},
          },
          leftRoomIds: [],
        ),
      );

    expect(store, same(account.threadUnread));
    expect(Room(id: _roomId, client: account).unreadBadgeCount, 2);
  });

  test('gives each account its own store', () {
    final first = _account('account-a');
    final second = _account('account-b');
    final container = _container();

    first.threadUnread.markFollowed(_thread);

    final secondStore = container.read(threadUnreadStoreProvider(second))!;
    expect(secondStore, isNot(same(first.threadUnread)));
    expect(secondStore.followOf(_thread).isFollowing, isFalse);
  });

  test('gives none to a client that keeps no thread counters, nor to no '
      'client', () {
    final container = _container();

    expect(container.read(threadUnreadStoreProvider(MockClient())), isNull);
    expect(container.read(threadUnreadStoreProvider(null)), isNull);
  });

  test('leaves the store working for the readers outside Riverpod once the '
      'provider is gone', () {
    final account = _account('account-a');
    final container = _container();
    container.read(threadUnreadStoreProvider(account));
    var told = 0;
    account.threadUnread.addListener(() => told++);

    container.dispose();
    account.threadUnread.markFollowed(_thread);

    expect(told, 1);
    expect(account.threadUnread.isFollowed(_thread), isTrue);
  });
}

void _roomListTests() {
  late RecordingThreadClient first;
  late RecordingThreadClient second;

  setUp(() {
    first = _account('account-a');
    second = _account('account-b');
  });

  Future<List<int>> listenToRoomChanges(ProviderContainer container) async {
    final ticks = <int>[];
    final subscription = container
        .read(spaceDatasourceProvider)
        .watchRoomChanges()
        .listen(ticks.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    return ticks;
  }

  Future<void> followIn(ThreadUnreadStore store, ThreadRef thread) async {
    store.markFollowed(thread);
    await pumpEventQueue();
  }

  test('hears the thread counters of the active account only', () async {
    final container = _container(activeAccountOverrides(first));
    container.listen(spaceDatasourceProvider, (_, _) {});
    final ticks = await listenToRoomChanges(container);

    await followIn(second.threadUnread, _thread);
    expect(ticks, [1]);

    await followIn(first.threadUnread, _thread);
    expect(ticks, [1, 2]);
  });

  test('built after a switch, hears the account switched to and not the one '
      'left', () async {
    final container = _container(activeAccountOverridesFollowing());
    container.listen(spaceDatasourceProvider, (_, _) {});
    container.read(fakeActiveAccountProvider.notifier).set(first);
    await pumpEventQueue();
    container.read(fakeActiveAccountProvider.notifier).set(second);
    await pumpEventQueue();
    final ticks = await listenToRoomChanges(container);

    await followIn(first.threadUnread, _thread);
    expect(ticks, [1]);

    await followIn(second.threadUnread, _thread);
    expect(ticks, [1, 2]);
  });
}

class _SpyStore extends ChangeNotifier implements ThreadUnreadAccess {
  final asked = <String>[];

  @override
  final Listenable resolvedChanges = ChangeNotifier();

  @override
  Iterable<ThreadRef> get followedThreads {
    asked.add('followedThreads');
    return const [];
  }

  @override
  Future<Event?> threadRoot(
    ThreadRef thread, {
    bool serverFirst = false,
  }) async {
    asked.add('threadRoot');
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _activityTests() {
  late RecordingThreadClient account;
  late _SpyStore store;

  setUp(() {
    account = _account('account-a');
    when(account.rooms).thenReturn([]);
    when(account.onTimelineEvent).thenReturn(CachedStreamController<Event>());
    when(account.onHistoryEvent).thenReturn(CachedStreamController<Event>());
    store = _SpyStore();
  });

  ProviderContainer containerWithSpy() => _container([
    ...activeAccountOverrides(account),
    threadUnreadStoreProvider.overrideWith(
      (ref, client) => identical(client, account) ? store : null,
    ),
  ]);

  test(
    'lists the followed threads of the store of the active account',
    () async {
      final container = containerWithSpy();

      await container.read(activityDatasourceProvider).watchActivity().first;

      expect(store.asked, contains('followedThreads'));
    },
  );

  test('titles a mention in a thread from the store of the active '
      'account', () async {
    when(account.onRoomState).thenReturn(
      CachedStreamController<({String roomId, StrippedStateEvent state})>(),
    );
    final room = Room(id: _roomId, client: account)
      ..setState(
        Event(
          type: EventTypes.RoomMember,
          content: {'membership': Membership.join.name},
          stateKey: '@bob:example.com',
          eventId: r'$bob',
          senderId: '@bob:example.com',
          originServerTs: DateTime(2026, 11, 30),
          room: Room(id: _roomId, client: account),
        ),
      );
    when(account.getRoomById(_roomId)).thenReturn(room);
    when(account.database).thenReturn(StoredEvents([]));
    when(account.getNotifications(only: 'highlight', limit: 50)).thenAnswer(
      (_) async => GetNotificationsResponse(
        notifications: [
          Notification(
            actions: const [],
            read: false,
            roomId: _roomId,
            ts: 0,
            event: MatrixEvent(
              type: EventTypes.Message,
              content: {
                'msgtype': MessageTypes.Text,
                'body': '@alice look',
                'm.relates_to': {
                  'rel_type': RelationshipTypes.thread,
                  'event_id': _thread.rootEventId,
                },
              },
              eventId: r'$mention',
              senderId: '@bob:example.com',
              originServerTs: DateTime(2026, 11, 30),
            ),
          ),
        ],
      ),
    );
    final container = containerWithSpy();

    await container.read(activityMentionsDatasourceProvider).getMentions();

    expect(store.asked, contains('threadRoot'));
  });
}
