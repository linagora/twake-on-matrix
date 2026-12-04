import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';

void main() {
  testWidgets(
    'toLocalizedString_whenTheInviteBackCannotBeSent_saysTheServerIsUnreachable',
    (tester) async {
      late String message;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Builder(
            builder: (context) {
              message = const InviteBackFailedException(
                'offline',
              ).toLocalizedString(context);
              return const SizedBox();
            },
          ),
        ),
      );

      expect(message, 'No connection to the server');
    },
  );
}
