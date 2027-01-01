import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports — TimelineChunk is not yet exported publicly
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/meeting/widgets/meeting_content.dart';
import 'package:twake_chat/presentation/extensions/meeting/meeting_time_zone_extension.dart';
import 'package:twake_chat/providers/clock_provider.dart';
import 'package:twake_chat/pages/chat/events/message/message_container.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_builder.dart';
import 'package:twake_chat/pages/chat/events/message_content.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';
import 'package:twake_chat/utils/extension/basic_event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/translation/event_translation_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview.dart';

import '../../../fake_client.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.account);

  final Client account;

  @override
  List<Client?> get currentClients => [account];

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

void main() {
  const meetUrl = 'https://meet.example.com';
  const joinUrl = '$meetUrl/abc-defg-hij';
  const calendarUrl = 'https://calendar.example.com/events/event-1';
  late Client client;

  setUpAll(() async {
    client = await getClient();
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  Room roomOf({bool encrypted = false}) {
    final room = Room(
      client: client,
      id: encrypted ? '!secret:example.com' : '!plain:example.com',
      membership: Membership.join,
    );
    if (encrypted) {
      room.setState(
        StrippedStateEvent(
          type: EventTypes.Encryption,
          content: {'algorithm': 'm.megolm.v1.aes-sha2'},
          senderId: '@alice:example.com',
          stateKey: '',
        ),
      );
    }
    return room;
  }

  Map<String, Object?> meeting([Map<String, Object?> extra = const {}]) => {
    'uid': 'event-1',
    'title': 'Roadmap review',
    'start': '2026-11-12T09:00:00Z',
    'end': '2026-11-12T10:00:00Z',
    'all_day': false,
    'time_zone': 'Europe/Paris',
    'video_conference_url': joinUrl,
    'url': calendarUrl,
    ...extra,
  };

  Event message({
    Map<String, Object?>? key,
    Map<String, Object?> extra = const {},
    String type = EventTypes.Message,
    String? senderId,
    Room? room,
    Map<String, Object?>? unsigned,
  }) => Event(
    type: type,
    content: {
      'msgtype': MessageTypes.Text,
      'body': 'Raw meeting text $joinUrl',
      Meeting.contentKey: key ?? meeting(),
      ...extra,
    },
    eventId: r'$meeting',
    senderId: senderId ?? '@alice:example.com',
    originServerTs: DateTime.utc(2026, 11, 1),
    room: room ?? roomOf(),
    unsigned: unsigned,
  );

  Future<void> pump(
    WidgetTester tester,
    Event event, {
    String? meetBaseUrl = meetUrl,
    Locale locale = const Locale('en'),
    double width = 600,
    bool use24Hour = false,
  }) async {
    final now = DateTime.utc(2026, 11, 20);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [clockProvider.overrideWithValue(() => now)],
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: locale,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(alwaysUse24HourFormat: use24Hour),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: width,
                child: MessageContent(
                  event,
                  videoCallBaseUrl: meetBaseUrl,
                  textColor: Colors.black,
                  endOfBubbleWidget: const SizedBox.shrink(),
                  ownMessage: false,
                  timeline: Timeline(
                    room: event.room,
                    chunk: TimelineChunk(events: [event]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  String readerTime(int day, int hour) =>
      DateTime(2026, 11, day, hour).toUtc().toIso8601String();

  Event morningMessage() => message(
    key: meeting({'start': readerTime(12, 9), 'end': readerTime(12, 10)}),
  );

  Finder filledButton(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(FilledButton));

  for (final encrypted in [false, true]) {
    testWidgets('shows a card instead of the text (encrypted: $encrypted)', (
      tester,
    ) async {
      final event = message(room: roomOf(encrypted: encrypted));
      expect(event.room.encrypted, encrypted);

      await pump(tester, event);

      expect(find.byType(MeetingContent), findsOneWidget);
      expect(find.byType(TwakeLinkPreview), findsNothing);
      expect(find.textContaining('Raw meeting text'), findsNothing);
      expect(find.text('Roadmap review'), findsOneWidget);
      expect(filledButton('Join'), findsOneWidget);
      expect(find.byTooltip('Copy link'), findsOneWidget);
      expect(find.text('See in your Calendar'), findsOneWidget);
      expect(find.text('calendar.example.com'), findsOneWidget);
    });
  }

  for (final (locale, line) in const [
    (Locale('en'), 'Thursday, November 12, 2026 · 9:00 AM – 10:00 AM'),
    (Locale('fr'), 'jeudi 12 novembre 2026 · 09:00 – 10:00'),
  ]) {
    testWidgets('gives the hours of the reader in $locale', (tester) async {
      await pump(tester, morningMessage(), locale: locale);

      expect(find.text(line), findsOneWidget);
    });
  }

  for (final (rule, month, day) in const [
    ('FREQ=WEEKLY', 'Nov', '26'),
    ('FREQ=WEEKLY;COUNT=2', 'Nov', '19'),
    ('FREQ=HOURLY', 'Nov', '12'),
  ]) {
    testWidgets('shows the occurrence of the day for $rule', (tester) async {
      await pump(
        tester,
        message(
          key: meeting({
            'start': '2026-11-12T12:00:00Z',
            'end': '2026-11-12T12:30:00Z',
            'time_zone': 'UTC',
            'recurrence': {'rrule': rule, 'exdates': [], 'overrides': []},
          }),
        ),
      );

      final tile = tester.widget<LinagoraEventDateIcon>(
        find.byType(LinagoraEventDateIcon),
      );
      expect((tile.month, tile.day), (month, day));
      expect(find.textContaining('November $day, 2026'), findsOneWidget);
    });
  }

  testWidgets('names both days of a meeting that crosses midnight', (
    tester,
  ) async {
    await pump(
      tester,
      message(
        key: meeting({'start': readerTime(12, 23), 'end': readerTime(13, 1)}),
      ),
    );

    expect(
      find.text(
        'Thursday, November 12, 2026 11:00 PM – '
        'Friday, November 13, 2026 1:00 AM',
      ),
      findsOneWidget,
    );
  });

  testWidgets('follows the 24-hour setting of the device', (tester) async {
    await pump(
      tester,
      message(
        key: meeting({'start': readerTime(12, 14), 'end': readerTime(12, 15)}),
      ),
      use24Hour: true,
    );

    expect(
      find.text('Thursday, November 12, 2026 · 14:00 – 15:00'),
      findsOneWidget,
    );
  });

  testWidgets('gives one date for an all-day meeting ending past midnight', (
    tester,
  ) async {
    await pump(
      tester,
      message(
        key: meeting({
          'all_day': true,
          'start': '2026-11-21T00:00:00Z',
          'end': '2026-11-22T00:00:01Z',
        }),
      ),
    );

    expect(find.text('Saturday, November 21, 2026'), findsOneWidget);
  });

  testWidgets('gives one date for an all-day meeting of one day', (
    tester,
  ) async {
    await pump(
      tester,
      message(
        key: meeting({
          'all_day': true,
          'start': '2026-11-21T00:00:00Z',
          'end': '2026-11-22T00:00:00Z',
        }),
      ),
    );

    expect(find.text('Saturday, November 21, 2026'), findsOneWidget);
  });

  testWidgets('excludes the end day of a longer all-day meeting', (
    tester,
  ) async {
    await pump(
      tester,
      message(
        key: meeting({
          'all_day': true,
          'start': '2026-11-21T00:00:00Z',
          'end': '2026-11-24T00:00:00Z',
        }),
      ),
    );

    expect(
      find.text('Saturday, November 21, 2026 – Monday, November 23, 2026'),
      findsOneWidget,
    );
  });

  testWidgets('titles the card with the semibold title style', (tester) async {
    await pump(tester, message());

    final title = tester.widget<Text>(find.text('Roadmap review'));
    final token = LinagoraTextThemeExtension.material().titleSemibold;
    expect(title.style?.fontSize, token.fontSize);
    expect(title.style?.fontWeight, token.fontWeight);
  });

  testWidgets('puts the day of the reader on a tile beside the title', (
    tester,
  ) async {
    await pump(tester, morningMessage());

    final tileFinder = find.byType(LinagoraEventDateIcon);
    final tile = tester.widget<LinagoraEventDateIcon>(tileFinder);
    expect((tile.month, tile.day), ('Nov', '12'));
    expect(
      tester.getRect(find.text('Roadmap review')).left,
      greaterThan(tester.getRect(tileFinder).right),
    );
  });

  testWidgets('names the zone of the hours on its own line', (tester) async {
    final start = DateTime(2026, 11, 12, 9);
    final offset = start.timeZoneOffset.utcOffsetLabel;
    final name = start.timeZoneName.timeZoneAbbreviation;

    await pump(tester, morningMessage());

    expect(
      find.text(name == null ? offset : '$name time ($offset)'),
      findsOneWidget,
    );
  });

  testWidgets('names no zone and keeps the day of an all-day meeting', (
    tester,
  ) async {
    await pump(
      tester,
      message(
        key: meeting({
          'all_day': true,
          'start': '2026-11-21T00:00:00Z',
          'end': '2026-11-22T00:00:00Z',
        }),
      ),
    );

    expect(find.textContaining('UTC'), findsNothing);
    final tile = tester.widget<LinagoraEventDateIcon>(
      find.byType(LinagoraEventDateIcon),
    );
    expect(tile.day, '21');
  });

  testWidgets('spreads Join over the card, the copy beside it', (tester) async {
    await pump(tester, message(), width: 320);

    final card = tester.getRect(find.byType(MeetingContent));
    final join = tester.getRect(filledButton('Join'));
    final copy = tester.getRect(find.byTooltip('Copy link'));
    expect(join.width, greaterThan(card.width / 2));
    expect(copy.left, greaterThanOrEqualTo(join.right));
    expect(copy.center.dy, moreOrLessEquals(join.center.dy, epsilon: 1));
  });

  testWidgets('shows the host of a link that is not Meet, never as Join', (
    tester,
  ) async {
    await pump(
      tester,
      message(
        key: meeting({
          'video_conference_url': 'https://meet.example.com.evil.com:8443/a',
        }),
      ),
    );

    expect(find.text('Join'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('meet.example.com.evil.com:8443'), findsOneWidget);
    expect(find.byTooltip('Copy link'), findsOneWidget);
  });

  testWidgets('does not highlight Join without a configured Meet', (
    tester,
  ) async {
    await pump(tester, message(), meetBaseUrl: null);

    expect(find.text('Join'), findsNothing);
    expect(find.text('meet.example.com'), findsOneWidget);
  });

  testWidgets('has no button for a missing link', (tester) async {
    await pump(
      tester,
      message(key: meeting({'video_conference_url': null, 'url': null})),
    );

    expect(find.byType(MeetingContent), findsOneWidget);
    expect(find.byType(ButtonStyleButton), findsNothing);
  });

  testWidgets('copies the link to join', (tester) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pump(tester, message());

    await tester.tap(find.byTooltip('Copy link'));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    expect(copied, [
      {'text': joinUrl},
    ]);
  });

  testWidgets('copies quietly when the card is gone meanwhile', (tester) async {
    final copy = Completer<void>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') await copy.future;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pump(tester, message());

    await tester.tap(find.byTooltip('Copy link'));
    await tester.pumpWidget(const SizedBox.shrink());
    copy.complete();
    await tester.pumpAndSettle(const Duration(seconds: 5));

    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a narrow bubble with a long title and host', (
    tester,
  ) async {
    await pump(
      tester,
      message(
        key: meeting({
          'title': 'a' * 200,
          'video_conference_url': 'https://${'a' * 60}.evil.com/x',
          'url': 'https://${'b' * 60}.evil.com/x',
        }),
      ),
      width: 220,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('${'a' * 60}.evil.com'), findsOneWidget);
  });

  testWidgets('stays plain text when the key is no meeting', (tester) async {
    await pump(
      tester,
      message(
        key: meeting({'start': 'soon'}),
        extra: {'body': 'Raw meeting text'},
      ),
    );

    expect(find.byType(MeetingContent), findsNothing);
    expect(find.byType(TwakeLinkPreview), findsOneWidget);
  });

  testWidgets('fits the bubble to the card, the time on its own line', (
    tester,
  ) async {
    final event = message(
      key: meeting({'all_day': true}),
      extra: {'body': 'long meeting text ' * 40},
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: MessageContentBuilder(
                event: event,
                selectMode: false,
                timeline: Timeline(
                  room: event.room,
                  chunk: TimelineChunk(events: [event]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(MessageContentBuilder)).width,
      tester.getSize(find.byType(MeetingContent)).width,
    );
    final time = find.byType(MessageTime);
    expect(time, findsOneWidget);
    expect(
      tester.getRect(time).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(MeetingContent)).bottom),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  });

  for (final selectMode in [true, false]) {
    testWidgets(
      'acts on a tap only out of selection (selecting: $selectMode)',
      (tester) async {
        final copied = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') copied.add(call.arguments);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        final event = message();
        var selections = 0;
        final content = MessageContentBuilder(
          event: event,
          selectMode: selectMode,
          onSelect: (_) => selections++,
          timeline: Timeline(
            room: event.room,
            chunk: TimelineChunk(events: [event]),
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThemeData(
                extensions: [LinagoraTextThemeExtension.material()],
              ),
              locale: const Locale('en'),
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: MessageContainer(
                    event: event,
                    selected: false,
                    selectMode: selectMode,
                    onSelect: (_) => selections++,
                    row: Align(alignment: Alignment.centerLeft, child: content),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byTooltip('Copy link'), warnIfMissed: false);
        await tester.pump(const Duration(seconds: 5));

        expect(copied, hasLength(selectMode ? 0 : 1));
        expect(selections, selectMode ? 1 : 0);
        for (final label in ['meet.example.com', 'See in your Calendar']) {
          expect(
            find.text(label).hitTestable().evaluate(),
            hasLength(selectMode ? 0 : 1),
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 1));
      },
    );
  }

  group('is a meeting', () {
    test('only as an m.text', () {
      expect(message().meeting, isNotNull);
      for (final msgtype in [MessageTypes.Notice, MessageTypes.Emote]) {
        expect(message(extra: {'msgtype': msgtype}).meeting, isNull);
      }
    });

    test('only once decrypted', () {
      expect(message(type: EventTypes.Encrypted).meeting, isNull);
    });

    test('until it is redacted', () {
      final event = message(
        unsigned: {
          'redacted_because': {
            'type': EventTypes.Redaction,
            'content': <String, Object?>{},
            'event_id': r'$redaction',
            'sender': '@alice:example.com',
            'origin_server_ts': 0,
          },
        },
      );

      expect(event.redacted, isTrue);
      expect(event.meeting, isNull);
    });
  });

  for (final (shape, relation) in const [
    ('a message', <String, Object?>{}),
    (
      'a reply',
      <String, Object?>{
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$other'},
        },
      },
    ),
  ]) {
    test('follows the latest edit of $shape', () {
      final original = message(extra: relation);
      String? titleAfter(Map<String, Object?> newContent) {
        final edit = Event(
          type: EventTypes.Message,
          content: {
            'msgtype': MessageTypes.Text,
            'body': '* edited',
            'm.new_content': {
              'msgtype': MessageTypes.Text,
              'body': 'edited',
              ...newContent,
            },
            'm.relates_to': {
              'rel_type': RelationshipTypes.edit,
              'event_id': original.eventId,
            },
          },
          eventId: r'$edit',
          senderId: original.senderId,
          originServerTs: DateTime.utc(2026, 11, 2),
          room: original.room,
        );
        final timeline = Timeline(
          room: original.room,
          chunk: TimelineChunk(events: [edit, original]),
        );
        return original
            .getDisplayEventWithoutEditEvent(timeline)
            .meeting
            ?.title;
      }

      expect(
        titleAfter({
          Meeting.contentKey: meeting({'title': 'Moved'}),
        }),
        'Moved',
      );
      expect(titleAfter(const {}), isNull);
      expect(
        titleAfter({
          'msgtype': MessageTypes.Notice,
          Meeting.contentKey: meeting({'title': 'Moved'}),
        }),
        isNull,
      );
    });
  }

  group('cannot be edited', () {
    late Room room;
    late _FakeMatrixState matrix;

    setUp(() {
      room = roomOf();
      client.rooms
        ..removeWhere((known) => known.id == room.id)
        ..add(room);
      matrix = _FakeMatrixState(client);
    });

    tearDown(() => client.rooms.removeWhere((known) => known.id == room.id));

    Event own({
      Map<String, Object?>? key,
      Map<String, Object?> extra = const {},
    }) => message(key: key, extra: extra, senderId: client.userID, room: room);

    test('by its sender', () {
      expect(
        own(key: meeting({'start': 'soon'})).canEditEvents(matrix),
        isTrue,
      );
      expect(own().canEditEvents(matrix), isFalse);
    });

    test('even when sent as a reply', () {
      const reply = {
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$other'},
        },
      };

      expect(
        own(
          key: meeting({'start': 'soon'}),
          extra: reply,
        ).canEditEvents(matrix),
        isTrue,
      );
      expect(own(extra: reply).canEditEvents(matrix), isFalse);
    });
  });

  test('cannot be translated', () {
    expect(
      message(key: meeting({'start': 'soon'})).translatableMessage.kind,
      MessageTextKind.text,
    );
    expect(message().translatableMessage.isTranslatable, isFalse);
  });

  Map<String, Object?> forwardEditedReply({
    required Map<String, Object?> newContent,
    String msgtype = MessageTypes.Text,
  }) {
    final original = message(
      extra: {
        'msgtype': msgtype,
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$other'},
        },
      },
    );
    final edit = Event(
      type: EventTypes.Message,
      content: {
        'msgtype': MessageTypes.Text,
        'body': '* edited',
        'm.new_content': newContent,
        'm.relates_to': {
          'rel_type': RelationshipTypes.edit,
          'event_id': original.eventId,
        },
      },
      eventId: r'$edit',
      senderId: original.senderId,
      originServerTs: DateTime.utc(2026, 11, 2),
      room: original.room,
    );
    return original
        .getDisplayEventWithoutEditEvent(
          Timeline(
            room: original.room,
            chunk: TimelineChunk(events: [edit, original]),
          ),
        )
        .formatContentForwards();
  }

  for (final (change, newKey) in [
    ('moved', {'title': 'Moved'}),
    ('removed', null),
  ]) {
    test('forwards the latest edit of a reply, meeting $change', () {
      final forwarded = forwardEditedReply(
        newContent: {
          'msgtype': MessageTypes.Text,
          'body': 'edited',
          if (newKey != null) Meeting.contentKey: meeting(newKey),
        },
      );

      expect(
        forwarded[Meeting.contentKey],
        newKey == null ? isNull : meeting(newKey),
      );
      expect(forwarded.containsKey(Meeting.contentKey), newKey != null);
    });
  }

  for (final (from, to) in [
    (MessageTypes.Notice, MessageTypes.Text),
    (MessageTypes.Text, MessageTypes.Notice),
  ]) {
    test('forwards a reply edited from $from to $to as $to', () {
      final forwarded = forwardEditedReply(
        msgtype: from,
        newContent: {
          'msgtype': to,
          'body': 'edited',
          Meeting.contentKey: meeting({'title': 'Moved'}),
        },
      );

      expect(forwarded['msgtype'], to);
      expect(forwarded[Meeting.contentKey], meeting({'title': 'Moved'}));
    });
  }

  test('keeps its card when forwarded', () {
    final forwarded = message(
      extra: {
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$other'},
        },
      },
    ).formatContentForwards();

    expect(forwarded[Meeting.contentKey], meeting());
    expect(forwarded['msgtype'], MessageTypes.Text);
  });
}
