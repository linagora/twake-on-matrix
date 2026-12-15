import 'package:flutter/semantics.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/chat/events/message/message_container.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../../fake_client.dart';

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = await getClient();
  final room = Room(id: '!room:example.org', client: client);

  Event message(String id, String body) => Event(
    content: {'body': body, 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: id,
    senderId: '@bob:example.org',
    originServerTs: DateTime(2026, 12, 15),
    room: room,
  );

  final events = [
    message(r'$1', 'Alpha body'),
    message(r'$2', 'Bravo body'),
    message(r'$3', 'Charlie body'),
  ];

  setUp(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDown(() => getIt.reset());

  Future<void> pumpList(WidgetTester tester) {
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

  Finder rowOf(String body) => find.bySemanticsLabel(RegExp(body));

  SemanticsData data(WidgetTester tester, String body) =>
      tester.getSemantics(rowOf(body)).getSemanticsData();

  bool? checked(WidgetTester tester, String body) {
    final d = data(tester, body);
    if (!d.hasFlag(SemanticsFlag.hasCheckedState)) return null;
    return d.hasFlag(SemanticsFlag.isChecked);
  }

  testWidgets('in selection mode each message is one node naming sender and '
      'body, unchecked', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpList(tester);

    for (final body in ['Alpha', 'Bravo', 'Charlie']) {
      expect(rowOf(body), findsOneWidget);
      expect(checked(tester, body), isFalse);
      expect(data(tester, body).label, contains('bob'));
    }
    handle.dispose();
  });

  testWidgets('selecting two then deselecting one flips the right nodes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpList(tester);

    await tester.tap(find.byType(MessageContainer).at(0));
    await tester.tap(find.byType(MessageContainer).at(1));
    await tester.pump();
    expect(checked(tester, 'Alpha'), isTrue);
    expect(checked(tester, 'Bravo'), isTrue);
    expect(checked(tester, 'Charlie'), isFalse);

    await tester.tap(find.byType(MessageContainer).at(0));
    await tester.pump();
    expect(checked(tester, 'Alpha'), isFalse);
    expect(checked(tester, 'Bravo'), isTrue);
    expect(checked(tester, 'Charlie'), isFalse);
    handle.dispose();
  });
}
