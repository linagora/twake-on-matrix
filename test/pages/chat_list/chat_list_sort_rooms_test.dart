import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart' as provider;
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/pages/chat_list/chat_list_sort_rooms.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/deleted_chat_extension.dart';
import 'package:twake_chat/widgets/matrix.dart';

class _Client extends Fake implements Client {
  bool logged = true;

  @override
  String get clientName => 'test';

  @override
  bool isLogged() => logged;

  @override
  bool get pinInvitedRooms => false;

  @override
  bool get pinUnreadRooms => false;

  @override
  final Map<String, BasicEvent> accountData = {};

  @override
  String get userID => '@me:example.com';

  @override
  final Set<String> roomPreviewLastEvents = {};

  @override
  final _Database database = _Database();

  @override
  Future<MatrixEvent> getOneRoomEvent(String roomId, String eventId) async =>
      throw MatrixException.fromJson({
        'errcode': 'M_NOT_FOUND',
        'error': 'Event not found',
      });
}

class _Database extends Fake implements DatabaseApi {
  List<Event> events = [];

  /// Replaces [events] when the rooms have different messages.
  List<Event> Function(Room room)? eventsOf;

  Event? target;

  bool failsToReadTarget = false;

  /// How long the messages of a room take to read, by room ID.
  Duration Function(Room room) delay = (_) => Duration.zero;

  @override
  Future<Event?> getEventById(String eventId, Room room) async {
    if (failsToReadTarget) throw Exception('closed');
    return target;
  }

  @override
  Future<List<Event>> getEventList(
    Room room, {
    int start = 0,
    bool onlySending = false,
    int? limit,
  }) async {
    final wait = delay(room);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    return eventsOf?.call(room) ?? events;
  }
}

class _MatrixState extends Mock implements MatrixState {
  _MatrixState(this.client);

  @override
  final Client client;

  @override
  final initSettingsCompleter = Completer<void>()..complete();

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_MatrixState';
}

void main() {
  late _Client client;
  late ProviderContainer container;
  late Room room;
  late ValueNotifier<bool> sortingRoomsNotifier;
  List<Room>? built;

  setUp(() {
    client = _Client();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [activeMatrixClientProvider.overrideWithValue(client)],
    );
    room = Room(id: '!room:example.com', client: client);
    sortingRoomsNotifier = ValueNotifier(true);
    built = null;
  });

  tearDown(() => sortingRoomsNotifier.dispose());

  Widget sortRooms(List<Room> rooms, {bool hasMatrixState = false}) {
    Widget child = ChatListSortRooms(
      rooms: rooms,
      sortingRoomsNotifier: sortingRoomsNotifier,
      builder: (sortedRooms, _) {
        built = sortedRooms;
        return const SizedBox();
      },
    );
    if (hasMatrixState) {
      child = provider.Provider<MatrixState>.value(
        value: _MatrixState(client),
        child: child,
      );
    }
    return UncontrolledProviderScope(container: container, child: child);
  }

  testWidgets('drops the rooms of a client that logged out before the sort', (
    tester,
  ) async {
    await tester.pumpWidget(sortRooms([room]));
    expect(built, [room]);

    client.logged = false;
    await tester.pumpWidget(sortRooms([room]));

    expect(built, isEmpty);
  });

  testWidgets('drops the sorted rooms of a client that logged out', (
    tester,
  ) async {
    await tester.pumpWidget(sortRooms([room], hasMatrixState: true));
    await tester.pumpAndSettle();
    expect(sortingRoomsNotifier.value, isFalse);
    expect(built, [room]);

    client.logged = false;
    await tester.pumpWidget(sortRooms([room], hasMatrixState: true));

    expect(built, isEmpty);
  });

  testWidgets('drops a room that left the list before the new sort ends', (
    tester,
  ) async {
    final other = Room(id: '!other:example.com', client: client);
    await tester.pumpWidget(sortRooms([room, other], hasMatrixState: true));
    await tester.pumpAndSettle();
    expect(built, unorderedEquals([room, other]));

    // A sync took [other] out of the list (left on another client).
    await tester.pumpWidget(sortRooms([room], hasMatrixState: true));

    expect(built, [room]);
  });

  testWidgets('keeps the unsorted rooms when no account is active', (
    tester,
  ) async {
    FutureBuilder.debugRethrowError = true;
    addTearDown(() => FutureBuilder.debugRethrowError = false);
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [activeMatrixClientProvider.overrideWithValue(null)],
    );

    await tester.pumpWidget(sortRooms([room], hasMatrixState: true));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(sortingRoomsNotifier.value, isTrue);
    expect(built, [room]);
  });

  Event message(
    String id,
    int sentAt, {
    Map<String, Object?> relatesTo = const {},
    EventStatus status = EventStatus.synced,
  }) => Event(
    status: status,
    content: {
      'body': 'Hello',
      'msgtype': MessageTypes.Text,
      if (relatesTo.isNotEmpty) 'm.relates_to': relatesTo,
    },
    type: EventTypes.Message,
    eventId: id,
    senderId: '@bob:example.com',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(sentAt),
    room: room,
  );

  Future<RoomPreviewResult?> previewOfDeletedChat(WidgetTester tester) async {
    client.accountData[deletedChatsAccountDataType] = BasicEvent(
      type: deletedChatsAccountDataType,
      content: {
        room.id: {'before_ts': 1000},
      },
    );
    Map<String, RoomPreviewResult?> previews = {};
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: provider.Provider<MatrixState>.value(
          value: _MatrixState(client),
          child: ChatListSortRooms(
            rooms: [room],
            sortingRoomsNotifier: sortingRoomsNotifier,
            builder: (_, previewByRoomId) {
              previews = previewByRoomId;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return previews[room.id];
  }

  for (final (sentAt, preview) in [
    (1000, isA<RoomPreviewEmpty>()),
    (1001, isA<RoomPreviewFound>()),
  ]) {
    testWidgets('the preview of a deleted chat never goes back to a message '
        'sent at $sentAt', (tester) async {
      client.database.events = [message(r'$older', sentAt)];

      expect(await previewOfDeletedChat(tester), preview);
    });

    testWidgets('the preview of a deleted chat never shows the edit of a '
        'message sent at $sentAt', (tester) async {
      client.database
        ..target = message(r'$original', sentAt)
        ..events = [
          message(
            r'$edit',
            2000,
            relatesTo: {
              'rel_type': RelationshipTypes.edit,
              'event_id': r'$original',
            },
          ),
        ];

      expect(await previewOfDeletedChat(tester), preview);
    });
  }

  testWidgets('an edit with no target leaves the preview unavailable and the '
      'list sorted', (tester) async {
    client.database.events = [
      message(r'$edit', 2000, relatesTo: {'rel_type': RelationshipTypes.edit}),
    ];

    expect(await previewOfDeletedChat(tester), isA<RoomPreviewUnavailable>());
    expect(tester.takeException(), isNull);
    expect(sortingRoomsNotifier.value, isFalse);
  });

  testWidgets('a newer edit of a message the server no longer has is not '
      'shown', (tester) async {
    client.database.events = [
      message(
        r'$edit',
        2000,
        relatesTo: {'rel_type': RelationshipTypes.edit, 'event_id': r'$gone'},
      ),
    ];

    expect(await previewOfDeletedChat(tester), isA<RoomPreviewUnavailable>());
  });

  testWidgets('the preview of a deleted chat keeps a message still to send', (
    tester,
  ) async {
    client.database.events = [
      message(r'$failed', 1000, status: EventStatus.error),
    ];

    expect(await previewOfDeletedChat(tester), isA<RoomPreviewFound>());
  });

  testWidgets('a newer reply in an old thread lists the chat with no preview', (
    tester,
  ) async {
    room.lastEvent = message(
      r'$reply',
      2000,
      relatesTo: {'rel_type': 'm.thread', 'event_id': r'$root'},
    );
    client.database.events = [room.lastEvent!, message(r'$root', 1000)];

    expect(await previewOfDeletedChat(tester), isA<RoomPreviewEmpty>());
    expect(client.hidesDeletedChat(room), isFalse);
  });

  testWidgets('a preview that cannot be dated is not shown', (tester) async {
    final threads = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = false;
    addTearDown(() => AppConfig.threadsEnabled = threads);
    client.database.failsToReadTarget = true;
    room.lastEvent = message(
      r'$edit',
      2000,
      relatesTo: {'rel_type': RelationshipTypes.edit, 'event_id': r'$original'},
    );

    expect(await previewOfDeletedChat(tester), isA<RoomPreviewUnavailable>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('the previews of many rooms are read together', (tester) async {
    client.database.delay = (_) => const Duration(milliseconds: 100);
    final rooms = [
      for (var i = 0; i < 40; i++)
        Room(id: '!room$i:example.com', client: client),
    ];

    await tester.pumpWidget(sortRooms(rooms, hasMatrixState: true));
    // Four seconds when read one after the other.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(sortingRoomsNotifier.value, isFalse);
  });

  testWidgets('a slow room does not lose the previews already read when the '
      'list changes', (tester) async {
    final slow = Room(id: '!slow:example.com', client: client);
    final reads = <String>[];
    client.database.delay = (room) {
      reads.add(room.id);
      return room == slow ? const Duration(seconds: 2) : Duration.zero;
    };

    await tester.pumpWidget(sortRooms([slow, room], hasMatrixState: true));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpWidget(sortRooms([slow, room], hasMatrixState: true));
    await tester.pump(const Duration(seconds: 5));

    expect(sortingRoomsNotifier.value, isFalse);
    expect(reads.where((id) => id == room.id), hasLength(1));
  });

  testWidgets('a preview that ends after a newer sort is shown and sorts the '
      'list again', (tester) async {
    final other = Room(id: '!other:example.com', client: client);
    client.database.eventsOf = (r) => [
      message(r'$old', r == room ? 1000 : 2000),
    ];
    await tester.pumpWidget(sortRooms([room, other], hasMatrixState: true));
    await tester.pumpAndSettle();
    expect(built, [other, room]);

    client.database
      ..eventsOf = ((_) => [message(r'$new', 3000)])
      ..delay = (_) => const Duration(seconds: 2);
    room.onUpdate.add(room.id);
    await tester.pump();
    await tester.pumpWidget(sortRooms([room, other], hasMatrixState: true));
    await tester.pump(const Duration(milliseconds: 10));
    // Another change of the list, while the new message is still read.
    await tester.pumpWidget(sortRooms([room, other], hasMatrixState: true));
    await tester.pump(const Duration(milliseconds: 10));
    expect(built, [other, room]);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(built, [room, other]);
  });
}
