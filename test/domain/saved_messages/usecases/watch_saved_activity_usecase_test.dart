import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_message_items_repository.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';
import 'package:twake_chat/domain/saved_messages/usecases/watch_saved_activity_usecase.dart';

class _FakeSavedMessages implements SavedMessagesRepository {
  final StreamController<List<SavedMessageRef>> changes = StreamController();

  @override
  Stream<List<SavedMessageRef>> watchSavedMessages() => changes.stream;

  @override
  List<SavedMessageRef> readSavedMessages() => const [];

  @override
  Future<void> updateSavedMessages(SavedMessagesChange change) async {}
}

class _FakeItems implements SavedMessageItemsRepository {
  final List<String> asked = [];

  final Set<String> loaded = {};

  Completer<void>? gate;

  @override
  Future<ActivityItem> activityItemOf(SavedMessageRef ref) async {
    asked.add(ref.eventId);
    await gate?.future;
    return ActivityItem(
      kind: ActivityKind.saved,
      roomId: ref.roomId,
      roomName: 'Room',
      time: ref.savedAt,
      authorName: 'Alice',
      eventId: ref.eventId,
      quote: 'text of ${ref.eventId}',
      isInLoadedHistory: loaded.contains(ref.eventId),
    );
  }
}

void main() {
  SavedMessageRef ref(String eventId) => SavedMessageRef(
    roomId: '!room:example.org',
    eventId: eventId,
    savedAt: DateTime.utc(2026, 11, 27),
  );

  test('lists the saved messages in the saved order, looking up each one '
      'once, loaded or not', () async {
    final saved = _FakeSavedMessages();
    final items = _FakeItems()..loaded.add('a');
    final seen = <List<String?>>[];
    final subscription = WatchSavedActivityUseCase(saved, items)
        .execute()
        .listen((list) => seen.add([for (final item in list) item.eventId]));
    addTearDown(subscription.cancel);

    saved.changes.add([ref('a'), ref('b')]);
    await pumpEventQueue();
    saved.changes.add([ref('c'), ref('a'), ref('b')]);
    await pumpEventQueue();

    expect(seen, [
      ['a', 'b'],
      ['c', 'a', 'b'],
    ]);
    expect(items.asked, ['a', 'b', 'c']);
  });

  test(
    'looks up the saved messages together, not one after the other',
    () async {
      final saved = _FakeSavedMessages();
      final items = _FakeItems()..gate = Completer<void>();
      final seen = <List<String?>>[];
      final subscription = WatchSavedActivityUseCase(saved, items)
          .execute()
          .listen((list) => seen.add([for (final item in list) item.eventId]));
      addTearDown(subscription.cancel);

      saved.changes.add([ref('a'), ref('b'), ref('c')]);
      await pumpEventQueue();

      expect(items.asked, ['a', 'b', 'c']);
      expect(seen, isEmpty);

      items.gate!.complete();
      await pumpEventQueue();

      expect(seen, [
        ['a', 'b', 'c'],
      ]);
    },
  );

  test(
    'forgets an unsaved message, so saving it again looks it up again',
    () async {
      final saved = _FakeSavedMessages();
      final items = _FakeItems();
      final subscription = WatchSavedActivityUseCase(
        saved,
        items,
      ).execute().listen((_) {});
      addTearDown(subscription.cancel);

      saved.changes.add([ref('a')]);
      await pumpEventQueue();
      saved.changes.add([]);
      await pumpEventQueue();
      saved.changes.add([ref('a')]);
      await pumpEventQueue();

      expect(items.asked, ['a', 'a']);
    },
  );
}
