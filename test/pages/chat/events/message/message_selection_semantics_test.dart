import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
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

Future<void> _pumpList(WidgetTester tester, Room room) {
  final events = [for (final body in _bodies) _message(room, body)];
  final selected = <String>{};
  return tester.pumpWidget(
    MaterialApp(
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

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = await getClient();
  final room = Room(id: '!room:example.org', client: client);

  setUp(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDown(() => getIt.reset());

  _selectionModeTests(room);
}
