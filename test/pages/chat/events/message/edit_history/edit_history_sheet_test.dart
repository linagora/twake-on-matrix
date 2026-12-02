import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/exceptions/edit_history_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/edit_history/edit_history_sheet.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

MessageVersion _version(String body, DateTime sentAt) =>
    MessageVersion(body: body, sentAt: sentAt, senderId: '@alice:example.com');

Future<void> _pumpSheet(WidgetTester tester, LoadEditHistory load) =>
    tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: EditHistorySheet(loadVersions: load),
      ),
    );

Future<void> _spinsWhileTheVersionsLoad(WidgetTester tester) async {
  final pending = Completer<List<MessageVersion>>();

  await _pumpSheet(tester, () => pending.future);

  expect(find.text('Edit history'), findsOneWidget);
  expect(find.byType(CircularProgressIndicator), findsOneWidget);

  pending.complete([]);
  await tester.pumpAndSettle();
}

Future<void> _listsTheVersionsNewestFirst(WidgetTester tester) async {
  final today = DateTime.now();
  final earlier = DateTime(today.year, today.month, today.day, 0, 1);
  final later = earlier.add(const Duration(minutes: 1));
  final latest = later.add(const Duration(minutes: 1));

  await _pumpSheet(
    tester,
    () async => [
      _version('third', latest),
      _version('second', later),
      _version('first', earlier),
    ],
  );
  await tester.pumpAndSettle();

  final bodies = tester
      .widgetList<ListTile>(find.byType(ListTile))
      .map((tile) => (tile.title! as Text).data)
      .toList();
  expect(bodies, ['third', 'second', 'first']);
  expect(find.text('00:03 · current'), findsOneWidget);
  expect(find.text('00:02'), findsOneWidget);
  expect(find.text('00:01'), findsOneWidget);
  expect(find.byType(CircularProgressIndicator), findsNothing);
}

Future<void> Function(WidgetTester) _showsTheGenericErrorOn(
  Exception failure,
) => (tester) async {
  await _pumpSheet(tester, () async => throw failure);
  await tester.pumpAndSettle();

  expect(find.text('Oops, something went wrong…'), findsOneWidget);
  expect(find.byType(ListTile), findsNothing);
  expect(find.byType(CircularProgressIndicator), findsNothing);
};

Future<void> _loadsTheVersionsOnce(WidgetTester tester) async {
  var loads = 0;
  Future<List<MessageVersion>> load() async {
    loads++;
    return [];
  }

  await _pumpSheet(tester, load);
  await tester.pumpAndSettle();
  await _pumpSheet(tester, load);
  await tester.pumpAndSettle();

  expect(loads, 1);
}

void main() {
  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDownAll(() => GetIt.instance.reset());

  testWidgets(
    'the sheet is titled Edit history and spins while the versions load',
    _spinsWhileTheVersionsLoad,
  );

  testWidgets(
    'the versions are listed newest first, the newest marked current and '
    'the original last',
    _listsTheVersionsNewestFirst,
  );

  group(
    'a failed load shows the generic error, with no list and no spinner left',
    () {
      testWidgets(
        'the history cannot be loaded',
        _showsTheGenericErrorOn(
          const EditHistoryLoadFailedException(
            '!room:example.com',
            r'$original',
          ),
        ),
      );
      testWidgets(
        'the room is unknown',
        _showsTheGenericErrorOn(
          const EditHistoryRoomNotFoundException('!room:example.com'),
        ),
      );
    },
  );

  testWidgets(
    'the versions are loaded once, not on every rebuild',
    _loadsTheVersionsOnce,
  );
}
