import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/seen_by/seen_by_sheet.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

MessageReader _reader(String name, DateTime readAt) => MessageReader(
  userId: '@${name.toLowerCase()}:example.com',
  displayName: name,
  readAt: readAt,
);

Future<void> _pumpSheet(WidgetTester tester, LoadSeenBy load) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(null)],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: SeenBySheet(loadReaders: load),
        ),
      ),
    );

Future<void> _showsEachReaderWithNameAndLastSeenTime(
  WidgetTester tester,
) async {
  await _pumpSheet(
    tester,
    () async => [
      _reader('Alice', DateTime(2026, 11, 30, 10, 5)),
      _reader('Bob', DateTime(2026, 11, 30, 9)),
    ],
  );
  await tester.pumpAndSettle();

  expect(find.text('Seen by'), findsOneWidget);
  expect(find.text('Alice'), findsOneWidget);
  expect(find.text('Bob'), findsOneWidget);
  expect(find.textContaining('Last seen '), findsNWidgets(2));
  expect(
    tester.getTopLeft(find.text('Alice')).dy,
    lessThan(tester.getTopLeft(find.text('Bob')).dy),
  );
}

Future<void> _showsTheEmptyState(WidgetTester tester) async {
  await _pumpSheet(tester, () async => []);
  await tester.pumpAndSettle();

  expect(find.text('Nobody has seen this message yet'), findsOneWidget);
  expect(find.byType(ListTile), findsNothing);
}

Future<void> _showsAnErrorWhenLoadingFails(WidgetTester tester) async {
  await _pumpSheet(tester, () async => throw Exception('load failed'));
  await tester.pumpAndSettle();

  expect(find.text('Oops, something went wrong…'), findsOneWidget);
  expect(find.byType(ListTile), findsNothing);
  expect(find.byType(CircularProgressIndicator), findsNothing);
}

Future<void> _showsAProgressIndicatorWhileLoading(WidgetTester tester) async {
  await _pumpSheet(tester, () => Completer<List<MessageReader>>().future);
  await tester.pump();

  expect(find.byType(CircularProgressIndicator), findsOneWidget);
  expect(find.byType(ListTile), findsNothing);
}

Future<void> _loadsTheReadersOnce(WidgetTester tester) async {
  var loads = 0;
  Future<List<MessageReader>> load() async {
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
    'shows each reader with name and last seen time',
    _showsEachReaderWithNameAndLastSeenTime,
  );

  testWidgets('shows the empty state when nobody read it', _showsTheEmptyState);

  testWidgets(
    'shows an error when loading fails',
    _showsAnErrorWhenLoadingFails,
  );

  testWidgets(
    'shows a progress indicator while loading',
    _showsAProgressIndicatorWhileLoading,
  );

  testWidgets('loads the readers once', _loadsTheReadersOnce);
}
