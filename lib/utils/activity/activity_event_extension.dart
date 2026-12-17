import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

extension ActivityEventExtension on Event {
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
    return calcLocalizedBodyFallbackRemoveBreakLine(_appL10n);
  }

  static L10n get _appL10n {
    final locale = LocalizationService.currentLocale.value;
    return lookupL10n(
      L10n.delegate.isSupported(locale)
          ? locale
          : LocalizationService.fallbackLocale,
    );
  }

  bool get _hasCaption {
    final shown = relationshipType == RelationshipTypes.edit
        ? content.tryGetMap<String, Object?>('m.new_content') ?? content
        : content;
    final filename = shown.tryGet<String>('filename');
    final body = shown.tryGet<String>('body') ?? '';
    return switch (shown.tryGet<String>('msgtype')) {
      MessageTypes.Image || MessageTypes.Video =>
        filename != null && body.isNotEmpty && body != filename,
      _ => false,
    };
  }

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
