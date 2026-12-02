import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';

import '../../../../../fake_client.dart';

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  final client = await getClient();
  final room = Room(id: '!room:example.abc', client: client);

  Event original({bool redacted = false}) => Event(
    content: {'body': 'Edit me', 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: r'$original',
    senderId: '@alice:example.abc',
    originServerTs: DateTime.utc(2026, 11, 27, 10),
    room: room,
    unsigned: redacted
        ? {
            'redacted_because': {
              'type': EventTypes.Redaction,
              'event_id': r'$redaction',
              'sender': '@alice:example.abc',
              'origin_server_ts': 1700000120000,
              'content': <String, Object?>{},
            },
          }
        : null,
  );

  Event edit() => Event(
    content: {
      'body': '* Edited',
      'msgtype': MessageTypes.Text,
      'm.new_content': {'body': 'Edited', 'msgtype': MessageTypes.Text},
      'm.relates_to': {
        'rel_type': RelationshipTypes.edit,
        'event_id': r'$original',
      },
    },
    type: EventTypes.Message,
    eventId: r'$edit',
    senderId: '@alice:example.abc',
    originServerTs: DateTime.utc(2026, 11, 27, 10, 1),
    room: room,
  );

  Timeline timeline({required bool withEdit}) {
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    );
    if (withEdit) timeline.addAggregatedEvent(edit());
    return timeline;
  }

  test('an edited message offers its edit history', () {
    expect(
      MessageContentWithTimestampBuilder.offersEditHistory(
        original(),
        timeline(withEdit: true),
      ),
      isTrue,
    );
  });

  test('a message never edited does not offer an edit history', () {
    expect(
      MessageContentWithTimestampBuilder.offersEditHistory(
        original(),
        timeline(withEdit: false),
      ),
      isFalse,
    );
  });

  test('a deleted message does not offer its edit history', () {
    expect(
      MessageContentWithTimestampBuilder.offersEditHistory(
        original(redacted: true),
        timeline(withEdit: true),
      ),
      isFalse,
    );
  });

  testWidgets('the menu entry reads "Edit history" with the history icon '
      'and closes the menu with editHistory', (tester) async {
    Object? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<Object?>(
                MaterialPageRoute<Object?>(
                  builder: (menuContext) => TextButton.icon(
                    onPressed: () =>
                        MessageContextMenuAction.editHistory.onTap(menuContext),
                    icon: Icon(
                      MessageContextMenuAction.editHistory.getIcon(original()),
                    ),
                    label: Text(
                      MessageContextMenuAction.editHistory.getTitle(
                        menuContext,
                        original(),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.history), findsOneWidget);
    await tester.tap(find.text('Edit history'));
    await tester.pumpAndSettle();

    expect(result, 'editHistory');
  });
}
