// Code blocks are readable on their background in both themes: github colours
// on the light block, monokai (the library default) on the dark one.
import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/github.dart';
import 'package:flutter_highlight/themes/monokai.dart';
import 'package:flutter_matrix_html/flutter_html.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/html_message.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../fake_client.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

Future<void> _pump(WidgetTester tester, Room room, ThemeData theme) =>
    tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Provider<MatrixState>.value(
          value: _FakeMatrixState(room.client),
          child: Scaffold(
            body: HtmlMessage(
              html: '<pre><code class="language-dart">var a = 1;</code></pre>',
              room: room,
              linkStyle: const TextStyle(color: Colors.blue),
            ),
          ),
        ),
      ),
    );

void main() {
  late Room room;

  setUpAll(() async {
    final client = await getClient();
    room = Room(id: '!group:example.org', client: client);
  });

  group('HtmlMessage code block colours', () {
    testWidgets('in the light theme, code tokens use the github colours', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.light());

      expect(
        tester.widget<Html>(find.byType(Html)).codeBlockTheme,
        githubTheme,
      );
    });

    testWidgets('in the dark theme, code tokens keep the monokai colours', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.dark());

      final theme = tester.widget<Html>(find.byType(Html)).codeBlockTheme;
      expect(theme ?? monokaiTheme, monokaiTheme);
    });
  });
}
