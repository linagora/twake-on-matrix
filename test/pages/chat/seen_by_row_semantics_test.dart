import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';

import '../../fake_client.dart';

class _FakeUser extends Fake implements User {}

Widget _app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  locale: locale,
  localizationsDelegates: L10n.localizationsDelegates,
  supportedLocales: L10n.supportedLocales,
  home: Scaffold(body: child),
);

Widget _row({
  EventStatus? status,
  bool seen = false,
  Locale locale = const Locale('en'),
}) => _app(
  locale: locale,
  SeenByRow(
    eventStatus: status,
    getSeenByUsers: seen ? [_FakeUser()] : [],
    timelineOverlayMessage: false,
  ),
);

enum _Status {
  sending('Sending'),
  sent('Sent'),
  read('Read'),
  error('Failed to send');

  const _Status(this.label);

  final String label;

  Widget get widget => switch (this) {
    sending => _row(status: EventStatus.sending),
    sent => _row(status: EventStatus.synced),
    read => _row(status: EventStatus.synced, seen: true),
    error => _row(status: EventStatus.error),
  };
}

IconData? _iconOf(WidgetTester tester) =>
    tester.widget<Icon>(find.byType(Icon)).icon;

void _expectOnlyLabel(_Status status) {
  expect(find.bySemanticsLabel(status.label), findsOneWidget);
  for (final other in _Status.values.where((s) => s != status)) {
    expect(find.bySemanticsLabel(other.label), findsNothing);
  }
}

void _announcementTests() {
  for (final status in _Status.values) {
    testWidgets('a ${status.name} message announces "${status.label}" once', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(status.widget);

      _expectOnlyLabel(status);
      handle.dispose();
    });
  }
}

void _iconTests() {
  testWidgets('sent and read use different icons, not only a colour', (
    tester,
  ) async {
    await tester.pumpWidget(_Status.sent.widget);
    final sent = _iconOf(tester);
    await tester.pumpWidget(_Status.read.widget);
    final read = _iconOf(tester);

    expect(sent, isNot(read));
  });

  testWidgets('all four states use four distinct icons', (tester) async {
    final icons = <IconData?>{};
    for (final status in _Status.values) {
      await tester.pumpWidget(status.widget);
      icons.add(_iconOf(tester));
    }

    expect(icons, hasLength(4));
  });
}

const _markAsReadVerbs = {'fr': 'Lire', 'vi': 'Đọc'};

void _localeTests() {
  for (final MapEntry(key: language, value: verb) in _markAsReadVerbs.entries) {
    testWidgets('in "$language" a read message is not announced with the '
        '"mark as read" verb', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _row(status: EventStatus.synced, seen: true, locale: Locale(language)),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.done_all), findsOneWidget);
      expect(find.bySemanticsLabel(verb), findsNothing);
      handle.dispose();
    });
  }
}

Event _failedEvent(Room room) => Event(
  content: {'body': 'Hi', 'msgtype': MessageTypes.Text},
  type: EventTypes.Message,
  eventId: 'txid',
  senderId: room.client.userID!,
  originServerTs: DateTime(2026, 12, 15),
  status: EventStatus.error,
  room: room,
);

Widget _timelineTime(Room room) => _app(
  MessageTime(
    event: _failedEvent(room),
    showSeenIcon: true,
    timeline: Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    ),
    timelineOverlayMessage: false,
    room: room,
  ),
);

void _timelineTests(Room room) {
  testWidgets('a failed message in the timeline announces its state once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_timelineTime(room));

    expect(find.bySemanticsLabel('Failed to send'), findsOneWidget);
    handle.dispose();
  });
}

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = await getClient();
  final room = Room(id: '!room:example.abc', client: client);

  group('message status indicator', () {
    _announcementTests();
    _iconTests();
    _localeTests();
  });
  _timelineTests(room);
}
