import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_room_source.provider.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_room_source_impl.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';

import '../../../providers/fake_active_account.dart';
import 'thread_room_source_impl_test.mocks.dart';

class _Counters extends Fake implements ThreadUnreadAccess {
  final List<String> remembered = [];

  @override
  void rememberThreadReply(Event reply) => remembered.add(reply.eventId);
}

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<Encryption>(),
  MockSpec<Timeline>(),
])
void main() {
  const roomId = '!room:example.com';
  const rootId = r'$root';

  late MockClient client;
  late MockRoom room;
  late ThreadRoomSourceImpl source;

  Event event({
    required String eventId,
    String type = EventTypes.Message,
    Map<String, Object?> content = const {'msgtype': 'm.text', 'body': 'hi'},
    String? redacts,
    Room? inRoom,
  }) => Event(
    type: type,
    content: content,
    eventId: eventId,
    senderId: '@bob:example.com',
    originServerTs: DateTime.utc(2026, 11, 30),
    redacts: redacts,
    room: inRoom ?? room,
  );

  Event encrypted(String eventId) => event(
    eventId: eventId,
    type: EventTypes.Encrypted,
    content: const {
      'algorithm': 'm.megolm.v1.aes-sha2',
      'ciphertext': 'AwgAEnACgAkLmt6qF84IK',
      'session_id': 'late',
    },
  );

  setUp(() {
    client = MockClient();
    room = MockRoom();
    when(room.id).thenReturn(roomId);
    when(room.client).thenReturn(client);
    source = ThreadRoomSourceImpl(room, rootId, null);
  });

  group('loadRoot', () {
    test('gives up on a root that does not arrive within 10 seconds', () {
      fakeAsync((async) {
        when(
          room.getEventById(rootId),
        ).thenAnswer((_) => Completer<Event?>().future);
        var done = false;
        Event? root;
        source.loadRoot().then((event) {
          done = true;
          root = event;
        });

        async.elapse(const Duration(seconds: 9));
        expect(done, isFalse);

        async.elapse(const Duration(seconds: 1));
        expect(done, isTrue);
        expect(root, isNull);
      });
    });

    test('gives no root when the room fails to load it', () async {
      when(
        room.getEventById(rootId),
      ).thenAnswer((_) async => throw Exception('offline'));

      expect(await source.loadRoot(), isNull);
    });

    test('gives the root the room loaded', () async {
      final root = event(eventId: rootId);
      when(room.getEventById(rootId)).thenAnswer((_) async => root);

      expect(await source.loadRoot(), same(root));
    });
  });

  group('redactions', () {
    test('gives only the redactions of its own room', () async {
      final timelineEvents = CachedStreamController<Event>();
      when(client.onTimelineEvent).thenReturn(timelineEvents);
      final otherRoom = MockRoom();
      when(otherRoom.id).thenReturn('!other:example.com');
      final received = <String>[];
      final subscription = source.redactions.listen(
        (e) => received.add(e.eventId),
      );

      timelineEvents
        ..add(
          event(
            eventId: r'$elsewhere',
            type: EventTypes.Redaction,
            redacts: r'$r1',
            inRoom: otherRoom,
          ),
        )
        ..add(event(eventId: r'$message'))
        ..add(
          event(eventId: r'$here', type: EventTypes.Redaction, redacts: r'$r1'),
        );
      await pumpEventQueue();
      await subscription.cancel();

      expect(received, [r'$here']);
    });
  });

  test('gives the session keys the room receives', () async {
    final sessionKeys = CachedStreamController<String>();
    when(room.onSessionKeyReceived).thenReturn(sessionKeys);
    final received = <String>[];
    final subscription = source.sessionKeys.listen(received.add);

    sessionKeys.add('late');
    await pumpEventQueue();
    await subscription.cancel();

    expect(received, ['late']);
  });

  group('decrypt', () {
    late MockEncryption encryption;

    setUp(() {
      encryption = MockEncryption();
      when(client.encryption).thenReturn(encryption);
    });

    test('gives the reply its session decrypts', () async {
      final reply = encrypted(r'$r1');
      final decrypted = event(eventId: r'$r1');
      when(
        encryption.decryptRoomEvent(reply),
      ).thenAnswer((_) async => decrypted);

      expect(await source.decrypt(reply), same(decrypted));
    });

    test('gives nothing for a reply that stays encrypted', () async {
      final reply = encrypted(r'$r1');
      when(encryption.decryptRoomEvent(reply)).thenAnswer((_) async => reply);

      expect(await source.decrypt(reply), isNull);
    });

    test('gives nothing when the account has no encryption', () async {
      when(client.encryption).thenReturn(null);

      expect(await source.decrypt(encrypted(r'$r1')), isNull);
    });
  });

  group('liveEvents', () {
    late MockTimeline timeline;
    late List<Event> timelineEvents;
    void Function()? onUpdate;

    setUp(() {
      timeline = MockTimeline();
      timelineEvents = [event(eventId: r'$r1')];
      when(timeline.events).thenAnswer((_) => timelineEvents);
      onUpdate = null;
      when(room.getTimeline(onUpdate: anyNamed('onUpdate'))).thenAnswer((
        invocation,
      ) async {
        onUpdate = invocation.namedArguments[#onUpdate] as void Function()?;
        return timeline;
      });
    });

    test('opens no timeline before it is listened to', () {
      final live = source.liveEvents;

      expect(live, isA<Stream<List<Event>>>());
      verifyNever(room.getTimeline(onUpdate: anyNamed('onUpdate')));
    });

    test('opens its own timeline on the room and gives its events at once '
        'and on each update', () async {
      final received = <List<String>>[];
      final subscription = source.liveEvents.listen(
        (events) => received.add(events.map((e) => e.eventId).toList()),
      );
      await pumpEventQueue();

      timelineEvents = [event(eventId: r'$r2'), ...timelineEvents];
      onUpdate!();
      await pumpEventQueue();
      await subscription.cancel();

      verify(room.getTimeline(onUpdate: anyNamed('onUpdate'))).called(1);
      expect(received, [
        [r'$r1'],
        [r'$r2', r'$r1'],
      ]);
    });

    test('closes its timeline when the listener stops', () async {
      final subscription = source.liveEvents.listen((_) {});
      await pumpEventQueue();
      verifyNever(timeline.cancelSubscriptions());

      await subscription.cancel();

      verify(timeline.cancelSubscriptions()).called(1);
    });

    test('closes the timeline that opens after the listener stopped', () async {
      final opening = Completer<Timeline>();
      when(
        room.getTimeline(onUpdate: anyNamed('onUpdate')),
      ).thenAnswer((_) => opening.future);
      final received = <List<Event>>[];
      final subscription = source.liveEvents.listen(received.add);
      await pumpEventQueue();

      await subscription.cancel();
      opening.complete(timeline);
      await pumpEventQueue();

      verify(timeline.cancelSubscriptions()).called(1);
      expect(received, isEmpty);
    });

    test('gives no events and no error when the timeline cannot be '
        'opened', () async {
      when(
        room.getTimeline(onUpdate: anyNamed('onUpdate')),
      ).thenAnswer((_) async => throw Exception('database closed'));
      final received = <Object>[];
      final subscription = source.liveEvents.listen(
        received.add,
        onError: received.add,
      );
      await pumpEventQueue();
      await subscription.cancel();

      expect(received, isEmpty);
    });
  });

  group('rememberReply', () {
    test('gives the reply to the thread counters of the account', () {
      final counters = _Counters();

      ThreadRoomSourceImpl(
        room,
        rootId,
        counters,
      ).rememberReply(event(eventId: r'$r1'));

      expect(counters.remembered, [r'$r1']);
    });

    test('does nothing for an account that keeps no thread counters', () {
      expect(
        () => source.rememberReply(event(eventId: r'$r1')),
        returnsNormally,
      );
    });
  });

  group('provider', () {
    const thread = ThreadRef(roomId, rootId);

    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          activeMatrixClientProvider.overrideWith(
            (ref) => ref.watch(fakeActiveAccountProvider),
          ),
        ],
      );
      when(client.getRoomById(roomId)).thenReturn(room);
      container.read(fakeActiveAccountProvider.notifier).set(client);
    });

    test('reads the thread in the room of the active account, and follows '
        'a switch of account', () async {
      final otherClient = MockClient();
      final otherRoom = MockRoom();
      when(otherClient.getRoomById(roomId)).thenReturn(otherRoom);
      container.listen(threadRoomSourceProvider(thread), (_, _) {});

      await container.read(threadRoomSourceProvider(thread)).loadRoot();
      container.read(fakeActiveAccountProvider.notifier).set(otherClient);
      await container.read(threadRoomSourceProvider(thread)).loadRoot();

      verify(room.getEventById(rootId)).called(1);
      verify(otherRoom.getEventById(rootId)).called(1);
    });

    test('fails for a room the active account does not have', () {
      when(client.getRoomById(roomId)).thenReturn(null);

      expect(
        () => container.read(threadRoomSourceProvider(thread)),
        throwsA(
          isA<ProviderException>().having(
            (e) => e.exception,
            'exception',
            isA<StateError>(),
          ),
        ),
      );
    });
  });
}
