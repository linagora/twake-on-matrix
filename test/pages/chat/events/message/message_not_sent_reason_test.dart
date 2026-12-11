import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_not_sent_reason.dart';

void main() {
  testWidgets('says the server refused the text', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: MessageNotSentReason(maxWidth: 300)),
      ),
    );

    expect(find.text('Not sent · refused by the server'), findsOneWidget);
  });

  testWidgets('wraps within the bubble width in a row of unbounded width', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Row(
            mainAxisSize: MainAxisSize.min,
            children: [MessageNotSentReason(maxWidth: 60)],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(MessageNotSentReason)).width,
      lessThanOrEqualTo(60),
    );
  });
}
