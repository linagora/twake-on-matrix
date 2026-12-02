import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository.provider.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/exceptions/saved_messages_exception.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

import 'activity_test_support.dart';

class _FakeSavedMessages implements SavedMessagesRepository {
  _FakeSavedMessages(this.refs);

  List<SavedMessageRef> refs;

  Exception? updateError;

  Future<void>? answerAfter;

  @override
  Stream<List<SavedMessageRef>> watchSavedMessages() => Stream.value(refs);

  @override
  List<SavedMessageRef> readSavedMessages() => refs;

  @override
  Future<void> updateSavedMessages(SavedMessagesChange change) async {
    await answerAfter;
    final error = updateError;
    if (error != null) throw error;
    refs = change(refs);
  }
}

void main() {
  const designId = '!design:example.org';
  const salesId = '!sales:example.org';

  late FakeActivityRepository repository;
  late StreamController<List<ActivityItem>> saved;
  late _FakeSavedMessages store;

  final deck = ActivityItem(
    kind: ActivityKind.saved,
    roomId: designId,
    roomName: 'Design',
    time: 11.today,
    authorName: 'Frank Moore',
    quote: 'the deck is ready',
    eventId: r'$deck',
  );
  final lost = ActivityItem(
    kind: ActivityKind.saved,
    roomId: salesId,
    roomName: 'Sales',
    time: 9.today,
    authorName: '',
    eventId: r'$lost',
    isInLoadedHistory: false,
  );

  setUp(() {
    repository = FakeActivityRepository(
      items: [
        UnreadRoomItem(
          roomId: salesId,
          roomName: 'Sales',
          time: 12.today,
          lastMessage: 'numbers are in',
        ).item,
      ],
    );
    saved = StreamController<List<ActivityItem>>();
    store = _FakeSavedMessages([
      SavedMessageRef(roomId: designId, eventId: r'$deck', savedAt: 11.today),
      SavedMessageRef(roomId: salesId, eventId: r'$lost', savedAt: 9.today),
    ]);
    addTearDown(() => unawaited(saved.close()));
  });

  Future<void> pump(WidgetTester tester, {List<ActivityItem>? initial}) async {
    saved.add(initial ?? [deck, lost]);
    await pumpActivityPage(
      tester,
      ActivityPageSetup(
        repository: repository,
        saved: saved.stream,
        overrides: [savedMessagesRepositoryProvider.overrideWithValue(store)],
      ),
    );
  }

  List<String> stored() => [for (final ref in store.refs) ref.eventId];

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.textContaining(text, findRichText: true).first).dy;

  testWidgets('« Saved » lists the saved messages, newest first, with the '
      'sender, the room and the text', (tester) async {
    await pump(tester);
    await selectFilter(tester, 'Saved');

    expect(
      find.textContaining('Frank Moore', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Design'), findsOneWidget);
    expect(find.text('the deck is ready'), findsOneWidget);
    expect(find.text('numbers are in'), findsNothing);
    expect(
      top(tester, 'the deck is ready'),
      lessThan(top(tester, 'Message not in the history loaded here.')),
    );
  });

  testWidgets('a saved message not in the loaded history says so', (
    tester,
  ) async {
    await pump(tester);
    await selectFilter(tester, 'Saved');

    expect(
      find.text('Message not in the history loaded here.'),
      findsOneWidget,
    );
    expect(find.text('Sales'), findsOneWidget);
    expect(find.text(' saved', findRichText: true), findsNothing);
  });

  testWidgets('the saved messages are read only while « Saved » is shown', (
    tester,
  ) async {
    await pump(tester);

    expect(saved.hasListener, isFalse);

    await selectFilter(tester, 'Saved');

    expect(saved.hasListener, isTrue);
  });

  testWidgets('each saved row has a button that removes it from saved', (
    tester,
  ) async {
    await pump(tester);
    await selectFilter(tester, 'Saved');

    expect(find.text('Remove from saved'), findsNWidgets(2));
    expect(find.text('Mark as read'), findsNothing);

    await tester.tap(find.text('Remove from saved').first);
    await tester.pumpAndSettle();

    expect(stored(), [r'$lost']);
  });

  testWidgets('a removal that fails tells the user and keeps the message', (
    tester,
  ) async {
    store.updateError = SaveMessageFailedException(cause: Exception('network'));
    await pump(tester);
    await selectFilter(tester, 'Saved');

    await tester.tap(find.text('Remove from saved').first);
    await tester.pumpAndSettle();

    expect(find.text('Oops, something went wrong…'), findsOneWidget);
    expect(stored(), [r'$deck', r'$lost']);
  });

  testWidgets('a removal that fails after the page left tells nothing', (
    tester,
  ) async {
    final answer = Completer<void>();
    store
      ..answerAfter = answer.future
      ..updateError = SaveMessageFailedException(cause: Exception('network'));
    await pump(tester);
    await selectFilter(tester, 'Saved');

    await tester.tap(find.text('Remove from saved').first);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    answer.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('« All » does not show the saved messages', (tester) async {
    await pump(tester);

    expect(find.text('numbers are in'), findsOneWidget);
    expect(find.text('the deck is ready'), findsNothing);
    expect(find.text('Message not in the history loaded here.'), findsNothing);
  });

  testWidgets('touching a saved message opens the room on the message', (
    tester,
  ) async {
    await pump(tester);
    await selectFilter(tester, 'Saved');

    await tester.tap(find.text('the deck is ready'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        openedText(const RoomRoute(roomid: designId, event: r'$deck').location),
      ),
      findsOneWidget,
    );
  });

  testWidgets('touching a saved message not in the loaded history opens its '
      'room', (tester) async {
    await pump(tester);
    await selectFilter(tester, 'Saved');

    await tester.tap(find.text('Message not in the history loaded here.'));
    await tester.pumpAndSettle();

    expect(
      find.text(openedText(const RoomRoute(roomid: salesId).location)),
      findsOneWidget,
    );
  });

  testWidgets('a message saved on another device shows without a restart', (
    tester,
  ) async {
    await pump(tester, initial: [lost]);
    await selectFilter(tester, 'Saved');
    expect(find.text('the deck is ready'), findsNothing);

    saved.add([deck, lost]);
    await tester.pumpAndSettle();

    expect(find.text('the deck is ready'), findsOneWidget);
  });

  testWidgets('while the saved messages load, « Saved » shows a progress, '
      'not that nothing is saved', (tester) async {
    await pumpActivityPage(
      tester,
      ActivityPageSetup(
        repository: repository,
        saved: saved.stream,
        settle: false,
      ),
    );
    await selectFilterWhileLoading(tester, 'Saved');

    expect(
      find.byWidgetPredicate((widget) => widget is ProgressIndicator),
      findsWidgets,
    );
    expect(find.text('Nothing saved yet.'), findsNothing);

    saved.add(const []);
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate((widget) => widget is ProgressIndicator),
      findsNothing,
    );
    expect(find.text('Nothing saved yet.'), findsOneWidget);
  });

  testWidgets('« Saved » with nothing saved says so', (tester) async {
    await pump(tester, initial: const []);
    await selectFilter(tester, 'Saved');

    expect(find.text('Nothing saved yet.'), findsOneWidget);
  });
}
