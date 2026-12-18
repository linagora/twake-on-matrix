import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/scribe/exceptions/scribe_exception.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class TranslationFailureMessage {
  const TranslationFailureMessage();

  String? of(L10n l10n, Exception error) => switch (error) {
    final TranslationException translation => _ofTranslation(l10n, translation),
    final ScribeException scribe => _ofScribe(l10n, scribe),
    final DriveException drive => _ofDrive(l10n, drive),
    _ => l10n.translateMessageFailed,
  };

  String? _ofTranslation(L10n l10n, TranslationException error) =>
      switch (error) {
        TranslationNotAllowed() => l10n.scribeNotOffered,
        TranslationSignInRequired() => null,
        AutoTranslateSaveFailed() => l10n.autoTranslateSaveFailed,
      };

  String _ofScribe(L10n l10n, ScribeException error) => switch (error) {
    ScribeNotOffered() => l10n.scribeNotOffered,
    ScribeEmptyDraft() ||
    ScribeRewriteFailed() ||
    ScribeRoomNotFound() ||
    ScribeSwitchFailed() => l10n.translateMessageFailed,
  };

  String? _ofDrive(L10n l10n, DriveException error) => switch (error) {
    DriveSignInCancelled() || DriveSessionSuperseded() => null,
    DriveSignInFailed() ||
    DriveWorkplaceUnknown() ||
    DriveExchangeRejected() => l10n.scribeSignInFailed,
    DriveChatAppMissing() => l10n.driveChatAppMissing,
    DriveRateLimited() => l10n.scribeRateLimited,
    DriveTimedOut() => l10n.scribeTimedOut,
    DriveOffline() => l10n.translateMessageOffline,
    DriveNotConfigured() || DriveIntentFailed() => l10n.translateMessageFailed,
  };
}
