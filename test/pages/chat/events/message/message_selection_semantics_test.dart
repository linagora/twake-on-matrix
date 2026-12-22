import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_container.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../../fake_client.dart';

const _bodies = ['Alpha', 'Bravo', 'Charlie'];

Event _message(Room room, String body) => Event(
  content: {'body': '$body body', 'msgtype': MessageTypes.Text},
  type: EventTypes.Message,
  eventId: '\$$body',
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 12, 15),
  room: room,
);

Future<void> _pumpList(WidgetTester tester, Room room) =>
    _pumpEvents(tester, [for (final body in _bodies) _message(room, body)]);

Future<void> _pumpEvents(WidgetTester tester, List<Event> events) {
  final selected = <String>{};
  return tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => ListView(
            children: [
              for (final e in events)
                MessageContainer(
                  event: e,
                  row: const SizedBox(width: 120, height: 40),
                  selected: selected.contains(e.eventId),
                  selectMode: true,
                  onSelect: (event) => setState(() {
                    if (!selected.remove(event.eventId)) {
                      selected.add(event.eventId);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Finder _rowOf(String body) => find.bySemanticsLabel(RegExp(body));

SemanticsData _data(WidgetTester tester, String body) =>
    tester.getSemantics(_rowOf(body)).getSemanticsData();

bool? _checked(WidgetTester tester, String body) {
  final d = _data(tester, body);
  if (!d.hasFlag(SemanticsFlag.hasCheckedState)) return null;
  return d.hasFlag(SemanticsFlag.isChecked);
}

Future<void> _tapMessage(WidgetTester tester, int index) async {
  await tester.tap(find.byType(MessageContainer).at(index));
  await tester.pump();
}

void _expectChecked(WidgetTester tester, List<bool> expected) {
  for (final (i, body) in _bodies.indexed) {
    expect(_checked(tester, body), expected[i], reason: body);
  }
}

void _selectionModeTests(Room room) {
  testWidgets('in selection mode each message is one node naming sender and '
      'body, unchecked', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpList(tester, room);

    for (final body in _bodies) {
      expect(_rowOf(body), findsOneWidget);
      expect(_checked(tester, body), isFalse);
      expect(_data(tester, body).label, contains('bob'));
    }
    handle.dispose();
  });

  testWidgets('selecting two then deselecting one flips the right nodes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpList(tester, room);

    await _tapMessage(tester, 0);
    await _tapMessage(tester, 1);
    _expectChecked(tester, [true, true, false]);

    await _tapMessage(tester, 0);
    _expectChecked(tester, [false, true, false]);
    handle.dispose();
  });
}

Event _event(Room room, String senderId, String msgtype) => Event(
  content: {
    'body': msgtype == MessageTypes.Text ? 'Hello body' : 'holiday.jpg',
    'msgtype': msgtype,
    if (msgtype != MessageTypes.Text) 'url': 'mxc://example.org/abc',
  },
  type: EventTypes.Message,
  eventId: '\$$msgtype',
  senderId: senderId,
  originServerTs: DateTime(2026, 12, 15),
  room: room,
);

Future<String> _labelOf(WidgetTester tester, Event event) async {
  await _pumpEvents(tester, [event]);
  final said = event.messageType == MessageTypes.Text
      ? 'Hello body'
      : _media[event.messageType]!;
  return tester
      .getSemantics(find.bySemanticsLabel(RegExp(said)))
      .getSemanticsData()
      .label;
}

int _count(String label, String name) =>
    RegExp(RegExp.escape(name), caseSensitive: false).allMatches(label).length;

const _media = {
  MessageTypes.Image: 'sent a picture',
  MessageTypes.File: 'sent a file',
};

void _senderNameTests(Client client) {
  testWidgets('a sender without a display name is named by the localpart, '
      'never by the full Matrix id', (tester) async {
    final handle = tester.ensureSemantics();
    final room = Room(id: '!noname:example.org', client: client);

    final label = await _labelOf(
      tester,
      _event(room, '@bob:example.org', MessageTypes.Text),
    );

    expect(_count(label, 'bob'), 1);
    expect(label, isNot(contains('@')));
    expect(label, isNot(contains('example.org')));
    handle.dispose();
  });

  testWidgets('a sender with a display name is named by it', (tester) async {
    final handle = tester.ensureSemantics();
    final room = Room(id: '!named:example.org', client: client);
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        content: {'membership': 'join', 'displayname': 'Robert Smith'},
        senderId: '@bob:example.org',
        stateKey: '@bob:example.org',
      ),
    );

    final label = await _labelOf(
      tester,
      _event(room, '@bob:example.org', MessageTypes.Text),
    );

    expect(_count(label, 'Robert Smith'), 1);
    expect(label, isNot(contains('@bob')));
    handle.dispose();
  });

  testWidgets('an own message is never announced with the full Matrix id', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final room = Room(id: '!own:example.org', client: client);
    final me = client.userID!;

    final label = await _labelOf(tester, _event(room, me, MessageTypes.Text));

    expect(label, contains('Hello body'));
    expect(label, isNot(contains(me)));
    expect(label, isNot(contains('@')));
    expect(
      label,
      contains(RegExp('you|${me.localpart}', caseSensitive: false)),
    );
    handle.dispose();
  });

  for (final MapEntry(key: msgtype, value: sentence) in _media.entries) {
    testWidgets('a received $msgtype names its sender once', (tester) async {
      final handle = tester.ensureSemantics();
      final room = Room(id: '!media:example.org', client: client);

      final label = await _labelOf(
        tester,
        _event(room, '@bob:example.org', msgtype),
      );

      expect(label, contains(sentence));
      expect(_count(label, 'bob'), 1);
      expect(label, isNot(contains('@')));
      handle.dispose();
    });

    testWidgets('an own $msgtype names its sender once', (tester) async {
      final handle = tester.ensureSemantics();
      final room = Room(id: '!ownmedia:example.org', client: client);
      final me = client.userID!;

      final label = await _labelOf(tester, _event(room, me, msgtype));

      expect(label, contains(sentence));
      expect(_count(label, 'you') + _count(label, me.localpart!), 1);
      expect(label, isNot(contains('@')));
      handle.dispose();
    });
  }
}

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = await getClient();
  final room = Room(id: '!room:example.org', client: client);

  setUp(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDown(() => getIt.reset());

  _selectionModeTests(room);
  _senderNameTests(client);
}
