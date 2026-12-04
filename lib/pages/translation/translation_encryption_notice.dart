import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class TranslationEncryptionNotice {
  const TranslationEncryptionNotice();

  String? of(L10n l10n, ScribeRoom room, {required String? host}) {
    if (!room.isEncrypted) return null;
    if (host == null || host.isEmpty) return l10n.scribeSentOutsideEncryption;
    return l10n.scribeSentOutsideEncryptionTo(host);
  }
}
