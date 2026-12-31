import 'dart:io';

import 'package:collection/collection.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/matrix_events/event_type_rules.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/domain/model/call/call_line.dart';
import 'package:twake_chat/domain/model/extensions/string_extension.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/presentation/extensions/call_line_extension.dart';
import 'package:twake_chat/presentation/extensions/media_thumbnail_extension.dart';
import 'package:twake_chat/utils/clipboard.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/extension/event_info_extension.dart';
import 'package:twake_chat/utils/extension/event_status_custom_extension.dart';
import 'package:twake_chat/utils/extension/mime_type_extension.dart';
import 'package:twake_chat/utils/manager/storage_directory_manager.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_event_fields.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/utils/search/search_options.dart';
import 'package:twake_chat/utils/size_string.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/loading_dialog_result.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';

import 'matrix_file_extension.dart';

const _searchEngine = SearchEngine();
const _searchOptions = SearchOptions(diacriticSensitive: false);

final roomMentionPattern = RegExp(r'(?<![\w@])@room\b');

extension LocalizedBody on Event {
  Future<LoadingDialogResult<MatrixFile?>> getFile(
    BuildContext context,
  ) async => TwakeDialog.showFutureLoadingDialogFullScreen(
    future: downloadAndDecryptAttachment,
  );

  Future<String?> saveFile(
    BuildContext context, {
    MatrixFile? matrixFile,
  }) async {
    matrixFile ??= (await getFile(context)).result;

    return await matrixFile?.downloadFile(context);
  }

  String get filenameEllipsized {
    return filename.ellipsizeFileName;
  }

  String? get blurHash {
    return infoMap['xyz.amorgan.blurhash'] is String
        ? infoMap['xyz.amorgan.blurhash'] as String
        : null;
  }

  TwakeMimeType? get mimeType {
    return content
        .tryGetMap<String, dynamic>('info')
        ?.tryGet<String>('mimetype');
  }

  String get filename {
    return content.tryGet<String>('filename') ?? body;
  }

  String get thumbnailFilename {
    return 'thumbnail-$filename';
  }

  String? get fileType {
    return (filename.contains('.')
        ? filename.split('.').last.toUpperCase()
        : content
              .tryGetMap<String, dynamic>('info')
              ?.tryGet<String>('mimetype')
              ?.toUpperCase());
  }

  bool get isVideoOrImage =>
      [MessageTypes.Image, MessageTypes.Video].contains(messageType);

  bool get isCopyable => messageType == MessageTypes.Text;

  /// A link needs the final event id, which a sending or failed event lacks;
  /// a deleted message takes no action, as in the web app.
  bool get canCopyLink => status.isAvailable && !redacted;

  /// Whether a message menu offers Copy link: mobile only, as the web app
  /// has its own.
  bool showsCopyLink({required bool isMobile}) => isMobile && canCopyLink;

  bool isContains(String? searchTerm) => _searchEngine.matchesText(
    searchTerm ?? '',
    plaintextBody,
    options: _searchOptions,
  );

  bool get isSearchable =>
      messageType == MessageTypes.Text || messageType == MessageTypes.File;

  String? get firstValidUrl =>
      messageType == MessageTypes.Text ? text.getFirstValidUrl() : null;

  bool get isContainsLink => firstValidUrl != null;

  bool get isAFile => messageType == MessageTypes.File;

  void shareFile(BuildContext context) async {
    final matrixFile = await getFile(context);

    matrixFile.result?.share(context);
  }

  bool get isAttachmentSmallEnough =>
      infoMap['size'] is int &&
      (infoMap['size'] as int) < room.client.database.maxFileSize;

  bool get isThumbnailSmallEnough =>
      thumbnailInfoMap['size'] is int &&
      (thumbnailInfoMap['size'] as int) < room.client.database.maxFileSize;

  bool get showThumbnail =>
      [
        MessageTypes.Image,
        MessageTypes.Sticker,
        MessageTypes.Video,
      ].contains(messageType) &&
      (kIsWeb ||
          isAttachmentSmallEnough ||
          isThumbnailSmallEnough ||
          (content['url'] is String));

  Duration? get duration {
    return infoMap['duration'] is int
        ? Duration(milliseconds: infoMap['duration'] as int)
        : null;
  }

  String? get sizeString => content
      .tryGetMap<String, dynamic>('info')
      ?.tryGet<int>('size')
      ?.sizeString;

  MatrixFile? getMatrixFile() {
    final txId = unsigned?['transaction_id'] ?? eventId;
    return room.sendingFilePlaceholders[txId];
  }

  Size? getOriginalResolution() {
    if (infoMap['w'] != null && infoMap['h'] != null) {
      return Size(
        double.tryParse(infoMap['w'].toString()) ?? 0,
        double.tryParse(infoMap['h'].toString()) ?? 0,
      );
    }
    return null;
  }

  User? getUser() {
    return room.getParticipants().firstWhereOrNull(
      (user) => user.id == senderId,
    );
  }

  // Returns true when this event and the compared event do NOT belong to the
  // same visual sender group: different sender, non-message event in between,
  // or a date separator between them (different environment). Avatar, bubble
  // tail and display name all rely on this boundary.
  bool isSameSenderWith(Event? comparedEvent) {
    // If the compared event is null, it is assumed that the message is the newest.
    if (comparedEvent == null) {
      return true;
    }

    final isPreviousOrNextEventMessage = comparedEvent.isTimelineBubble;

    final isPreviousOrNextEventRedacted = {
      RelationshipTypes.edit,
    }.contains(comparedEvent.relationshipType);

    // Ignoring events that are not messages, stickers, encrypted or redaction.
    if (!isPreviousOrNextEventMessage) {
      return true;
    }

    if (isPreviousOrNextEventRedacted) {
      return true;
    }

    return senderId != comparedEvent.senderId ||
        !originServerTs.sameEnvironment(comparedEvent.originServerTs);
  }

  bool get isTimelineBubble =>
      EventTypeRules.messageContentTypes.contains(type) ||
      type == CallEventTypes.callLine ||
      isCallStarted;

  bool get isOwnMessage => senderId == room.client.userID;

  /// A text waiting for the connection stays pending, so a failed one was
  /// refused by the server.
  bool get isRefusedOwnText =>
      status.isError &&
      isOwnMessage &&
      type == EventTypes.Message &&
      messageType == MessageTypes.Text;

  /// An own message drawn on the other side, when [alignOwnRight] (the
  /// preference `alignOwnMessagesRightProvider`).
  bool shouldAlignOwnMessageInDifferentSide(bool alignOwnRight) =>
      isOwnMessage && alignOwnRight;

  bool shouldDisplayContextMenuInLeftBubble(bool alignOwnRight) =>
      alignOwnRight && _isContextMenuForLeftAlignedMessage();

  bool shouldDisplayContextMenuInRightBubble(bool alignOwnRight) =>
      !alignOwnRight || _isContextMenuForRightAlignedMessage();

  bool _isContextMenuForLeftAlignedMessage() => isOwnMessage;

  bool _isContextMenuForRightAlignedMessage() => !isOwnMessage;

  bool get timelineOverlayMessage =>
      {MessageTypes.Video, MessageTypes.Image}.contains(messageType) &&
      isVideoAvailable &&
      !isCaptionModeOrReply();

  bool get hideDisplayNameInBubbleChat => {
    MessageTypes.Video,
    MessageTypes.Image,
    MessageTypes.File,
  }.contains(messageType);

  bool hideDisplayName(
    Event? nextEvent, {
    required bool isMobile,
    required bool alignOwnRight,
  }) =>
      isMobile && room.isDirectChat ||
      (nextEvent?.type != CallEventTypes.callLine &&
          !isSameSenderWith(nextEvent)) ||
      (isOwnMessage && redacted) ||
      type == EventTypes.Encrypted ||
      shouldAlignOwnMessageInDifferentSide(alignOwnRight);

  bool get isPinned => room.pinnedEventIds.contains(eventId);

  static const _maxCopiedMediaSize = 100 * 1024 * 1024;

  Future<void> copy(
    BuildContext context,
    Timeline timeline, {
    TwakeClipboard? clipboard,
  }) async {
    clipboard ??= TwakeClipboard.instance;
    if (!isVideoOrImage) {
      return copyTextEvent(context, timeline, clipboard: clipboard);
    }
    final localFile = getMatrixFile();
    final mimeType = localFile?.mimeType ?? attachmentMimetype;
    final size = localFile?.size ?? infoMap.tryGet<int>('size') ?? 0;
    if (!TwakeClipboard.canCopyMedia(mimeType) || size > _maxCopiedMediaSize) {
      return copyTextEvent(context, timeline, clipboard: clipboard);
    }
    final l10n = L10n.of(context)!;
    try {
      final Uint8List bytes;
      if (localFile != null) {
        bytes = localFile.bytes;
      } else {
        final file = await _attachmentFile();
        if (await file.length() > _maxCopiedMediaSize) {
          if (!context.mounted) return;
          await copyTextEvent(context, timeline, clipboard: clipboard);
          return;
        }
        bytes = await file.readAsBytes();
      }
      await clipboard.copyMediaAsBytes(bytes, mimeType: mimeType);
      if (!context.mounted) return;
      TwakeSnackBar.show(context, l10n.copiedToClipboard);
    } catch (e, s) {
      Logs().e('copy(): failed to copy the media of $eventId', e, s);
      if (!context.mounted) return;
      TwakeSnackBar.show(context, l10n.copyImageFailed);
    }
  }

  // A failed decryption still returns the encrypted download.
  Future<File> _attachmentFile() async {
    final path = (await getFileInfo())?.filePath;
    if (path == null) throw StateError('No file for $eventId');
    if (isAttachmentEncrypted &&
        path !=
            await StorageDirectoryManager.instance.getDecryptedFilePath(
              eventId: eventId,
              fileName: filename,
            )) {
      throw StateError('$eventId could not be decrypted');
    }
    return File(path);
  }

  Future<void> copyTextEvent(
    BuildContext context,
    Timeline timeline, {
    TwakeClipboard? clipboard,
  }) async {
    await (clipboard ?? TwakeClipboard.instance).copyText(
      getSelectedEventString(context, timeline),
    );
    if (!context.mounted) return;
    TwakeSnackBar.show(context, L10n.of(context)!.textCopiedToClipboard);
  }

  /// The text shown for this event, so an edited caption or reply copies its
  /// latest text.
  String getSelectedEventString(BuildContext context, Timeline timeline) {
    final display = getDisplayEventWithoutEditEvent(timeline);
    if (isCaptionModeOrReply()) {
      return display.bodyWithoutReplyFallback;
    }
    return display.calcLocalizedBodyFallback(
      MatrixLocals(L10n.of(context)!),
      hideReply: true,
    );
  }

  /// Removes the leading reply fallback and its blank separator line only,
  /// so quote lines typed in the reply itself are preserved.
  String get bodyWithoutReplyFallback {
    final isFallbackPresent =
        body.startsWith('> <@') || body.startsWith('> * <@');
    if (!isReplyEvent() || !isFallbackPresent) return body;

    final lines = body.split('\n');
    final fallbackLength = lines.indexWhere((line) => !line.startsWith('> '));
    if (fallbackLength == -1) return '';

    final separatorLength = lines[fallbackLength].isEmpty ? 1 : 0;
    return lines.skip(fallbackLength + separatorLength).join('\n');
  }

  bool isBubbleEventEncrypted({bool isThumbnail = true}) {
    if (isThumbnail) {
      return hasThumbnail ? isThumbnailEncrypted : isAttachmentEncrypted;
    }
    return isAttachmentEncrypted;
  }

  /// Returns true if message contains only 1-6 emojis and is not a reply.
  /// Used to display emoji in enlarged size.
  ///
  /// When [timeline] is provided, evaluates against the latest edited content
  /// (display event) so that edits that add text return false, and edits that
  /// result in emoji-only content return true.
  bool isDisplayOnlyEmoji([Timeline? timeline]) {
    if (isCaptionModeOrReply()) return false;
    final target = timeline != null
        ? getDisplayEventWithoutEditEvent(timeline)
        : this;
    return target.onlyEmotes &&
        target.numberEmotes > 0 &&
        target.numberEmotes < 7;
  }

  TextStyle? textStyleForOnlyEmoji(BuildContext context) {
    switch (numberEmotes) {
      case 1:
        return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 79.5,
          color: Theme.of(context).colorScheme.onSurface,
        );
      case 2:
        return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 63.24,
          color: Theme.of(context).colorScheme.onSurface,
        );
      case 3:
        return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 54.2,
          color: Theme.of(context).colorScheme.onSurface,
        );
      case 4:
        return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 45.17,
          color: Theme.of(context).colorScheme.onSurface,
        );
      case 5:
        return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 36.14,
          color: Theme.of(context).colorScheme.onSurface,
        );
      case 6:
        return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 18.07,
          color: Theme.of(context).colorScheme.onSurface,
        );
      default:
        return Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        );
    }
  }

  // Same test as the server's room-mention push rules.
  bool get isRoomMention {
    final mentions = content.tryGetMap<String, Object?>('m.mentions');
    final claimsRoom = mentions != null
        ? mentions.tryGet<bool>('room') ?? false
        : body.contains(roomMentionPattern);
    return claimsRoom && room.canSendNotification(senderId);
  }

  TextStyle? getMessageTextStyle(BuildContext context, [Timeline? timeline]) {
    if (isDisplayOnlyEmoji(timeline)) {
      return textStyleForOnlyEmoji(context);
    }

    return Theme.of(
      context,
    ).extension<LinagoraTextThemeExtension>()!.bodyMedium4.copyWith(
      color: redacted
          ? Theme.of(context).colorScheme.onSurfaceVariant
          : Theme.of(context).colorScheme.onSurface,
    );
  }

  List<Client?> clientsInRoom(MatrixState? matrix) {
    if (matrix == null) {
      return [];
    }
    final clients = matrix.currentClients;
    clients.removeWhere((c) => c!.getRoomById(roomId!) == null);
    return clients;
  }

  bool isBadEncryptedEvent() {
    return room.encrypted &&
        (type == EventTypes.Encrypted &&
            messageType == MessageTypes.BadEncrypted);
  }

  bool canEditEvents(MatrixState? matrix) {
    if (room.isAbandonedDMRoom) return false;
    if (meeting != null) {
      return false;
    }

    final isAuthoredByCurrentClient = clientsInRoom(
      matrix,
    ).any((cl) => senderId == cl!.userID);

    if (isCaptionModeOrReply() && isAuthoredByCurrentClient) {
      return true;
    }

    if (isVideoOrImage || hasAttachment) {
      return false;
    }

    if (!room.canPostMessages) {
      return false;
    }

    if (isBadEncryptedEvent()) {
      return false;
    }

    return isAuthoredByCurrentClient;
  }

  bool get canDelete {
    // Error-status events are local-only — always removable by their sender.
    if (status.isError) return isOwnMessage;
    if (isOwnMessage) {
      return room.canSendRedactEvent;
    }
    return room.canRedactEventSentByOther;
  }

  bool hasReactionEvent({required Timeline timeline}) {
    final allReactionEvents = aggregatedEvents(
      timeline,
      RelationshipTypes.reaction,
    );

    return allReactionEvents.any(
      (e) =>
          e.content
              .tryGetMap<String, dynamic>('m.relates_to')
              ?.tryGet<String>('key') !=
          null,
    );
  }

  /// Checks if this event should be handled in caption mode.
  /// Returns true when:
  /// - Media/file events (image, video, file) with non-empty text that differs from filename, OR
  /// - Any reply event (to enable caption input when replying with media)
  ///
  /// This affects editing, copying, and UI rendering behavior across the app.
  bool isCaptionModeOrReply() {
    return ((messageType == MessageTypes.Image ||
                messageType == MessageTypes.Video ||
                messageType == MessageTypes.File) &&
            isBodyDiffersFromFilename()) ||
        isReplyEvent();
  }

  /// Returns true if the event's body text differs from its filename.
  /// Used to determine if a caption should be displayed for media files.
  ///
  /// Per the Matrix media-captions extension to `m.file`/`m.image`/
  /// `m.video`, `filename` is only set by clients that support captions,
  /// and only when there IS a caption; `body` then holds the caption while
  /// `filename` holds the original file name. When `filename` is absent,
  /// `body` IS the filename (e.g. Element does not support file captions
  /// and always sends the file name in `body` with no `filename` field),
  /// so it must not be treated as a caption.
  bool isBodyDiffersFromFilename() {
    final rawFilename = content.tryGet<String>('filename');
    if (rawFilename == null || text.isEmpty) return false;

    return text != rawFilename;
  }

  /// Returns true if this event is a reply to another event.
  bool isReplyEvent() {
    // With threads on, a thread reply carries m.in_reply_to only as a fallback
    // (is_falling_back: true); it is not a quote. With threads off, keep the
    // previous behavior: the quote is kept.
    return inReplyToEventId(includingFallback: !AppConfig.threadsEnabled) !=
        null;
  }

  bool isReplyEventWithAudio() {
    return isReplyEvent() && messageType == MessageTypes.Audio;
  }

  /// Checks if this event is the same as another event, considering both eventId and transaction_id.
  /// Returns true if events match by eventId or by transaction_id (for sending/sent events).
  bool isSameEvent(Event other) {
    // Compare event IDs
    if (eventId == other.eventId) {
      return true;
    }

    // Get transaction IDs from unsigned field
    final thisTransactionId = unsigned?['transaction_id'] as String?;
    final otherTransactionId = other.unsigned?['transaction_id'] as String?;

    // If both have transaction IDs, compare them
    if (thisTransactionId != null && otherTransactionId != null) {
      return thisTransactionId == otherTransactionId;
    }

    // Check if one event's eventId matches the other's transaction_id
    // This handles the case where a sending event (with transaction_id) is replaced
    // by a sent event (with eventId matching the transaction_id)
    if (thisTransactionId != null && thisTransactionId == other.eventId) {
      return true;
    }
    if (otherTransactionId != null && otherTransactionId == eventId) {
      return true;
    }

    return false;
  }

  /// Finds this event in the map using the same logic as isSameEvent.
  Event? findEventInMap(Map<String, Event> eventMap) {
    // Try to find by eventId
    final byEventId = eventMap[eventId];
    if (byEventId != null) return byEventId;

    // Try to find by transactionId
    final transactionId = unsigned?['transaction_id'] as String?;
    if (transactionId != null) {
      final byTransactionId = eventMap[transactionId];
      if (byTransactionId != null) return byTransactionId;
    }

    return null;
  }

  Event latestVersion(Timeline timeline) {
    if (redacted) return this;
    final edits = aggregatedEvents(
      timeline,
      RelationshipTypes.edit,
    ).where((e) => e.senderId == senderId && e.type == EventTypes.Message);
    if (edits.isEmpty) return this;
    return edits.reduce(
      (latest, current) => current.originServerTs.isAfter(latest.originServerTs)
          ? current
          : latest,
    );
  }

  Event getDisplayEventWithoutEditEvent(Timeline timeline) {
    final latestEdit = latestVersion(timeline);
    if (identical(latestEdit, this)) {
      return this;
    }

    final editEventJson = latestEdit.toJson();
    final editContent =
        editEventJson[MatrixEventFields.content] as Map<String, Object?>?;
    final newContent = editContent?[MatrixEventFields.newContent];

    if (newContent is! Map) {
      return this;
    }

    if (isCaptionModeOrReply()) {
      // For media/files with caption, preserve original event structure
      // and add the edited content
      final originalEventJson = toJson();
      originalEventJson[MatrixEventFields.content][MatrixEventFields
              .newContent] =
          newContent;
      originalEventJson[MatrixEventFields.content][MatrixEventFields.body] =
          newContent[MatrixEventFields.body];

      // Update formatted_body if it exists in the new content
      if (newContent[MatrixEventFields.formattedBody] != null) {
        originalEventJson[MatrixEventFields.content][MatrixEventFields
                .formattedBody] =
            newContent[MatrixEventFields.formattedBody];
        originalEventJson[MatrixEventFields.content][MatrixEventFields.format] =
            newContent[MatrixEventFields.format];
      } else {
        originalEventJson[MatrixEventFields.content].remove(
          MatrixEventFields.formattedBody,
        );
        originalEventJson[MatrixEventFields.content].remove(
          MatrixEventFields.format,
        );
      }

      return Event.fromJson(originalEventJson, room);
    }

    // For regular text messages, use the edited event structure
    editEventJson[MatrixEventFields.content] = newContent;
    return Event.fromJson(editEventJson, room);
  }

  bool isFileStoreable({bool getThumbnail = false}) {
    final database = room.client.database;
    final thisInfoMap = getThumbnail ? thumbnailInfoMap : infoMap;
    return thisInfoMap['size'] is int &&
        (thisInfoMap['size'] as int) <= database.maxFileSize;
  }

  /// Returns true if this event contains a GIF image.
  /// GIFs should be displayed as full images (not thumbnails) to preserve animation.
  bool get isGifImage {
    if (messageType != MessageTypes.Image) return false;

    final normalizedMimeType = mimeType?.toLowerCase().split(';').first.trim();
    if (normalizedMimeType == 'image/gif') return true;

    return filename.toLowerCase().endsWith('.gif');
  }
}

extension FutureEventExtension on Event {
  bool get isCallThreadRoot =>
      type == EventTypes.Message &&
      messageType == MessageTypes.Text &&
      !redacted &&
      content.containsKey(CallEventTypes.callThreadKey);

  // The sent body holds the caller's time; each reader sees their own.
  String callThreadRootText(L10n l10n) =>
      l10n.callStartedAt(DateFormat('HH:mm').format(originServerTs));

  bool get isCallStarted =>
      !redacted && CallEventTypes.isCallStarted(type, content);

  String callStartedText(L10n l10n) => senderId == room.client.userID
      ? l10n.callStartedByYou
      : l10n.callStartedBy(
          senderFromMemoryOrFallback.calcDisplayname(i18n: MatrixLocals(l10n)),
        );

  CallLine? get callLine => type == CallEventTypes.callLine && !redacted
      ? CallLine.fromContent(content, isOwn: senderId == room.client.userID)
      : null;

  Meeting? get meeting {
    if (type != EventTypes.Message || redacted) return null;
    final latest = _latestContent;
    final msgtype = latest.tryGet<String>('msgtype') ?? MessageTypes.Text;
    if (msgtype != MessageTypes.Text) return null;
    return Meeting.fromContent(latest[Meeting.contentKey]);
  }

  Map<String, Object?> get _latestContent =>
      content.tryGetMap<String, Object?>(MatrixEventFields.newContent) ??
      content;

  String? get fileCaption {
    final shownFilename = _shownContent.tryGet<String>('filename');
    if (messageType != MessageTypes.File || shownFilename == null) return null;
    final caption = _editContent == null
        ? bodyWithoutReplyFallback
        : _editContent!.tryGet<String>(MatrixEventFields.body) ?? '';
    if (caption.trim().isEmpty || caption == shownFilename) return null;
    return caption;
  }

  Map<String, Object?>? get _editContent =>
      relationshipType == RelationshipTypes.edit
      ? content.tryGetMap<String, Object?>(MatrixEventFields.newContent)
      : null;

  Map<String, Object?> get _shownContent => _editContent ?? content;

  String get chatListFileText =>
      (fileCaption ?? _shownContent.tryGet<String>('filename') ?? filename)
          .replaceAll(RegExp(r'\n'), ' ');

  static const Set<String> _captionedMessageTypes = {
    MessageTypes.Image,
    MessageTypes.Video,
    MessageTypes.File,
  };

  bool get _canHaveCaption =>
      type == EventTypes.Message &&
      !redacted &&
      _captionedMessageTypes.contains(messageType);

  /// The caption of an image, a video or a file, read as the body of a text
  /// message is for a notification, or null when it has none.
  ///
  /// The quote of a reply is cut before the text is compared with the file
  /// name: a reply without a caption has nothing in its body but the quote.
  String? get mediaCaption {
    final shownFilename = _shownContent.tryGet<String>('filename');
    if (!_canHaveCaption || !_shownBodyDiffersFrom(shownFilename)) return null;
    final caption = calcUnlocalizedBody(
      hideReply: true,
      hideEdit: true,
      plaintextBody: true,
      removeMarkdown: true,
    );
    if (caption.trim().isEmpty || caption == shownFilename) return null;
    return caption;
  }

  /// Compares them as sent: a file name may read as markdown.
  bool _shownBodyDiffersFrom(String? filename) {
    final shownBody = _shownContent.tryGet<String>(MatrixEventFields.body);
    if (filename == null || shownBody == null) return false;
    return shownBody.isNotEmpty && shownBody != filename;
  }

  String? get chatListMediaCaption =>
      mediaCaption?.replaceAll(RegExp(r'\n'), ' ');

  /// What a notification says of this event: the caption of an image, a video
  /// or a file when it has one, else the text the SDK gives.
  Future<String> calcNotificationBody(
    MatrixLocalizations i18n, {
    bool withSenderNamePrefix = false,
  }) async {
    final caption = mediaCaption;
    if (caption == null) {
      return calcLocalizedBody(
        i18n,
        withSenderNamePrefix: withSenderNamePrefix,
        plaintextBody: true,
        hideReply: true,
        hideEdit: true,
        removeMarkdown: true,
      );
    }
    if (!withSenderNamePrefix) return caption;
    // The SDK prefixes the sender's name to the text messages only.
    await fetchSenderUser();
    final sender = senderId == room.client.userID
        ? i18n.you
        : senderFromMemoryOrFallback.calcDisplayname(i18n: i18n);
    return '$sender: $caption';
  }

  String get chatListFileIcon => mimeType.getIcon(fileType: fileType);

  String? _stablePollStartText(L10n l10n) =>
      type == PollEventTypes.stableStart && !redacted
      ? l10n.startedAPoll(
          senderFromMemoryOrFallback.calcDisplayname(i18n: MatrixLocals(l10n)),
        )
      : null;

  Future<String> calcLocalizedBodyRemoveBreakLine(L10n l10n) async {
    if (isCallThreadRoot) return callThreadRootText(l10n);
    if (callLine case final line?) return line.previewText(l10n);
    if (isCallStarted) return callStartedText(l10n);
    if (_stablePollStartText(l10n) case final text?) return text;
    final body = await calcLocalizedBody(
      MatrixLocals(l10n),
      hideReply: true,
      hideEdit: true,
      plaintextBody: true,
      removeMarkdown: true,
    );

    return body.replaceAll(RegExp(r'\n'), ' ');
  }

  String calcLocalizedBodyFallbackRemoveBreakLine(L10n l10n) {
    if (isCallThreadRoot) return callThreadRootText(l10n);
    if (callLine case final line?) return line.previewText(l10n);
    if (isCallStarted) return callStartedText(l10n);
    if (_stablePollStartText(l10n) case final text?) return text;
    final body = calcLocalizedBodyFallback(
      MatrixLocals(l10n),
      hideReply: true,
      hideEdit: true,
      plaintextBody: true,
      removeMarkdown: true,
    );

    return body.replaceAll(RegExp(r'\n'), ' ');
  }

  Future<MatrixFile?> getPlaceholderMatrixFile(
    UploadManager uploadManager,
  ) async {
    final placeholder = getMatrixFile();
    if (placeholder != null) {
      return placeholder;
    }
    return await uploadManager.getMatrixFile(eventId, room: room);
  }

  Future<MatrixImageFile?> getPlaceholderMatrixImageFile(
    UploadManager uploadManager,
  ) async {
    final matrixFile = await getPlaceholderMatrixFile(uploadManager);
    if (matrixFile is MatrixImageFile) {
      return matrixFile;
    } else if (matrixFile is MatrixVideoFile) {
      // Try path-based thumbnail generation to avoid loading video bytes
      final uploadInfo = await uploadManager.getUploadFileInfo(
        eventId,
        room: room,
      );
      final filePath = uploadInfo?.fileInfo?.filePath;
      if (filePath != null) {
        return await room.generateVideoThumbnailFromPath(filePath);
      }
      // Fall back to bytes-based approach (web)
      return await room.generateVideoThumbnail(matrixFile);
    }
    return null;
  }
}
