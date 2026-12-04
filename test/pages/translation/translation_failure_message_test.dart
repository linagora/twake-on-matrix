import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/scribe/exceptions/scribe_exception.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/translation_failure_message.dart';

void main() {
  final l10n = lookupL10n(const Locale('en'));
  const message = TranslationFailureMessage();

  final cases = <(Exception, String?)>[
    (const TranslationNotAllowed(), l10n.scribeNotOffered),
    (const TranslationSignInRequired(), null),
    (const AutoTranslateSaveFailed(), l10n.autoTranslateSaveFailed),
    (const ScribeNotOffered(), l10n.scribeNotOffered),
    (const ScribeEmptyDraft(), l10n.translateMessageFailed),
    (const ScribeRewriteFailed(), l10n.translateMessageFailed),
    (const ScribeRoomNotFound(), l10n.translateMessageFailed),
    (const ScribeSwitchFailed(), l10n.translateMessageFailed),
    (const DriveSignInCancelled(), null),
    (const DriveSessionSuperseded(), null),
    (const DriveRateLimited(), l10n.scribeRateLimited),
    (const DriveTimedOut(), l10n.scribeTimedOut),
    (const DriveOffline(), l10n.translateMessageOffline),
    (
      const DriveSignInFailed(DriveSignInFailure.browser),
      l10n.scribeSignInFailed,
    ),
    (const DriveWorkplaceUnknown(), l10n.scribeSignInFailed),
    (const DriveExchangeRejected(), l10n.scribeSignInFailed),
    (const DriveChatAppMissing(), l10n.driveChatAppMissing),
    (const DriveNotConfigured(), l10n.translateMessageFailed),
    (const DriveIntentFailed(), l10n.translateMessageFailed),
    (const FormatException('other'), l10n.translateMessageFailed),
  ];

  for (final (error, expected) in cases) {
    test('${error.runtimeType} shows ${expected ?? 'nothing'}', () {
      expect(message.of(l10n, error), expected);
    });
  }
}
