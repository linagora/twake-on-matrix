import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/edit_content.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/file_widget/file_tile_widget.dart';

import '../../fake_client.dart';

void main() {
  const pdf = 'Contributions.pdf';
  late Room room;

  setUpAll(() async {
    room = Room(id: '!room:example.org', client: await getClient());
    GetIt.instance.registerSingleton(ResponsiveUtils());
  });

  tearDownAll(GetIt.instance.reset);

  Event fileReply(String body) => Event(
    content: {
      'msgtype': MessageTypes.File,
      'body': body,
      'filename': pdf,
      'url': 'mxc://example.org/abc',
      'info': {'mimetype': 'application/pdf', 'size': 1000},
      'm.relates_to': {
        'm.in_reply_to': {'event_id': r'$question:example.org'},
      },
    },
    type: EventTypes.Message,
    eventId: r'$file:example.org',
    senderId: '@alice:example.org',
    originServerTs: DateTime(2026, 12, 23),
    room: room,
  );

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    Builder(
      builder: (context) => MaterialApp(
        theme: TwakeThemes.buildTheme(context, Brightness.light),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: child),
      ),
    ),
  );

  Widget tile(Event event) => FileTileWidget(
    mimeType: event.mimeType,
    filename: event.filename,
    event: event,
  );

  Finder text(String value) => find.textContaining(value, findRichText: true);

  testWidgets('a downloaded file shows only its name', (tester) async {
    await pump(tester, tile(fileReply('')));

    expect(text(pdf), findsWidgets);
    expect(text('Unknown message format'), findsNothing);
  });

  testWidgets('a downloaded file shows its caption', (tester) async {
    await pump(tester, tile(fileReply('Here it is')));

    expect(text('Here it is'), findsWidgets);
  });

  testWidgets('the edit banner shows the file name', (tester) async {
    await pump(tester, EditContent(editEvent: fileReply('')));

    expect(text(pdf), findsOneWidget);
    expect(text('Unknown message format'), findsNothing);
  });

  testWidgets('the edit banner shows the file name, not the quoted message', (
    tester,
  ) async {
    final reply = fileReply('> <@bob:example.org> the report?\n\n')
      ..content.addAll({
        'format': 'org.matrix.custom.html',
        'formatted_body':
            '<mx-reply><blockquote>the report?</blockquote></mx-reply>',
      });

    await pump(tester, EditContent(editEvent: reply));

    expect(text(pdf), findsOneWidget);
  });

  testWidgets('the edit banner shows the caption', (tester) async {
    await pump(tester, EditContent(editEvent: fileReply('Here it is')));

    expect(text('Here it is'), findsOneWidget);
  });
}
