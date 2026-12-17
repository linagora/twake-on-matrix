import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

extension ActivityEventExtension on Event {
  /// The text a line of the Activity shows, as the chat list shows it.
  String get activityText {
    if (isAFile) return chatListFileText;
    if (_hasCaption) {
      return calcUnlocalizedBody(
        hideReply: true,
        hideEdit: true,
        plaintextBody: true,
        removeMarkdown: true,
      ).replaceAll(RegExp(r'\n'), ' ');
    }
    return calcLocalizedBodyFallbackRemoveBreakLine(
      lookupL10n(LocalizationService.currentLocale.value),
    );
  }

  bool get _hasCaption =>
      (messageType == MessageTypes.Image ||
          messageType == MessageTypes.Video) &&
      isBodyDiffersFromFilename();

  /// An event the server gave as it stores it, decrypted when it can be.
  Future<Event> decryptedBy(Client client) async {
    if (type != EventTypes.Encrypted || !client.encryptionEnabled) return this;
    try {
      return await client.encryption!.decryptRoomEvent(this);
    } catch (_) {
      return this;
    }
  }
}
