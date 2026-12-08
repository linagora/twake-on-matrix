import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart' hide Visibility;
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_builder.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../../fake_client.dart';

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  GetIt.instance.registerSingleton(ResponsiveUtils());
  tearDownAll(GetIt.instance.reset);

  final client = await getClient();
  final room = Room(id: '!room:example.abc', client: client);

  Event message(String eventId, EventStatus status, {bool isEdit = false}) =>
      Event(
        content: {
          'msgtype': MessageTypes.Text,
          'body': 'a first line that is much longer than the time\nhi',
          if (isEdit)
            'm.relates_to': {
              'rel_type': RelationshipTypes.edit,
              'event_id': r'$original',
            },
        },
        type: EventTypes.Message,
        eventId: eventId,
        senderId: client.userID!,
        originServerTs: DateTime.utc(2026, 12, 8),
        status: status,
        room: room,
      );

  testWidgets('a failed edit reserves a line under a short last line', (
    tester,
  ) async {
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    )..addAggregatedEvent(message('txid', EventStatus.error, isEdit: true));

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: MessageContentBuilder(
              event: message(r'$original', EventStatus.synced),
              timeline: timeline,
              selectMode: false,
            ),
          ),
        ),
      ),
    );

    expect(
      find.ancestor(
        of: find.text('Tap to retry', skipOffstage: false),
        matching: find.byType(Visibility, skipOffstage: false),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });
}
