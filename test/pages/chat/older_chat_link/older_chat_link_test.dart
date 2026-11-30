import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/older_chat_link/older_chat_link.dart';

Future<void> _pumpLink(WidgetTester tester, VoidCallback onOpen) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(body: OlderChatLink(onOpen: onOpen)),
    ),
  );
}

void main() {
  testWidgets('says the chat continues an older one and offers to open it', (
    tester,
  ) async {
    await _pumpLink(tester, () {});

    expect(find.text('This chat continues an older one.'), findsOneWidget);
    expect(
      find.widgetWithText(LinagoraButton, 'See older messages'),
      findsOneWidget,
    );
  });

  testWidgets('tapping See older messages opens the older chat once', (
    tester,
  ) async {
    var opened = 0;
    await _pumpLink(tester, () => opened++);

    await tester.tap(find.text('See older messages'));
    await tester.pump();

    expect(opened, 1);
  });
}
