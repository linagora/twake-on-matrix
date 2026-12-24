import 'dart:async';

import 'package:twake_chat/pages/drive_save/drive_save_controller.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_drive_entry.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository.provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';
import 'package:twake_chat/pages/forward/widgets/forwarded_label.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/forwarded_event_extension.dart';
import 'package:twake_chat/domain/seen_by/usecases/get_message_readers_usecase.provider.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';
import 'package:twake_chat/pages/chat/events/message/seen_by/seen_by_sheet.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/saved_messages/exceptions/saved_messages_exception.dart';
import 'package:twake_chat/domain/saved_messages/usecases/set_message_saved_usecase.provider.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/pages/chat/chat_horizontal_action_menu.dart';
import 'package:twake_chat/pages/chat/events/message/reply_content_widget.dart';
import 'package:twake_chat/pages/chat/events/images_builder/media_album_scope.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/media_album_context_extension.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/usecases/get_edit_history_usecase.provider.dart';
import 'package:twake_chat/pages/chat/events/message/display_name_widget.dart';
import 'package:twake_chat/pages/chat/events/message/edit_history/edit_history_sheet.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_builder.dart';
import 'package:twake_chat/pages/chat/events/message/album_menu_targets.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
import 'package:twake_chat/pages/chat/events/message/message_pull_down_menu.dart';
import 'package:twake_chat/pages/chat/events/message/message_reaction_dialog.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/message/message_not_sent_reason.dart';
import 'package:twake_chat/pages/chat/events/message/width_matched_footer.dart';
import 'package:twake_chat/pages/chat/events/message/multi_platform_message_container.dart';
import 'package:twake_chat/pages/chat/events/message_reactions.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';
import 'package:twake_chat/pages/chat/optional_selection_container_disabled.dart';
import 'package:twake_chat/pages/chat/optional_stack.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/utils/manager/upload_manager/models/retry_upload_result.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action_item.dart';
import 'package:twake_chat/widgets/context_menu/twake_context_menu_area.dart';
import 'package:twake_chat/widgets/mixins/twake_context_menu_mixin.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/pages/chat/seen_readers.dart';
import 'package:twake_chat/pages/poll/end_poll_flow.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/pages/scribe/providers/scribe_room_provider.dart';
import 'package:twake_chat/pages/translation/message_translation_controller.dart';
import 'package:twake_chat/pages/translation/translation_failure_message.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/pages/translation/translation_encryption_notice.dart';
import 'package:twake_chat/pages/translation/widgets/translation_language_sheet.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/translation/event_translation_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_drive_attachment_extension.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:overflow_view/overflow_view.dart';
import 'package:pull_down_button/pull_down_button.dart';

typedef ContextMenuBuilder = List<Widget> Function(BuildContext context);

class MessageContentWithTimestampBuilder extends ConsumerStatefulWidget {
  final Event event;
  final MatrixState? matrixState;
  final Event? nextEvent;
  final Event? previousEvent;
  final void Function(Event)? onSelect;
  final void Function(String)? scrollToEventId;
  final void Function()? onDisplayEmojiReaction;
  final void Function()? onHideEmojiReaction;
  final ValueNotifier<String?> isHoverNotifier;
  final bool selected;
  final Timeline timeline;

  /// Who stopped reading at this own message, from the list of the chat.
  final List<User> readers;
  final List<ContextMenuItemAction> listHorizontalActionMenu;
  final OnMenuAction? onMenuAction;
  final bool selectMode;
  final ContextMenuBuilder? menuChildren;
  final FocusNode? focusNode;
  final double maxWidth;
  final List<ContextMenuAction> listActions;
  final OnToggleEmojiReactionAction? onToggleEmojiReaction;
  final OnPickEmojiReactionAction? onPickEmojiReaction;
  final void Function(Event)? onLongPressMessage;
  final void Function(Event)? onReply;

  /// Null when "Start a thread" is not offered on this message.
  final void Function(Event)? onStartThread;
  final void Function(Event)? onMoveToThread;

  /// On the thread screen: the voice playlist stays in the thread.
  final bool inThread;
  final void Function(Event)? onEdit;
  final void Function(BuildContext, Event)? onDelete;
  final void Function(Event)? onForward;
  final void Function(Event)? onCopy;
  final void Function(Event)? onCopyLink;
  final void Function(Event)? onReport;
  final void Function(Event)? onPin;
  final void Function(Event)? saveToDownload;
  final void Function(Event)? saveToGallery;

  /// Album actions, given every image of the album, oldest first.
  final void Function(List<Event>)? onForwardAlbum;
  final void Function(List<Event>)? onSaveAlbumToGallery;
  final void Function(BuildContext, List<Event>)? onDeleteAlbum;
  final void Function(List<Event>)? onReportAlbum;
  final void Function(List<Event>)? onSelectAlbum;
  final void Function(Event caption)? onCopyAlbumCaption;
  final Future<void> Function(String emoji, List<Event> album)?
  onToggleAlbumReaction;
  final void Function(BuildContext context, Event, TapDownDetails, double)?
  onTapMoreButton;
  final Future<Category?>? recentEmojiFuture;
  final Future<void> Function(Event)? onRetryTextMessage;

  /// The summary of the thread of this message, inside its bubble.
  final Widget? threadCard;

  static const Key dialogSafeAreaKey = Key(
    'message_context_menu_dialog_safe_area',
  );

  const MessageContentWithTimestampBuilder({
    super.key,
    required this.event,
    this.matrixState,
    this.nextEvent,
    this.previousEvent,
    this.onSelect,
    this.scrollToEventId,
    this.onDisplayEmojiReaction,
    this.onHideEmojiReaction,
    this.selected = false,
    this.selectMode = true,
    required this.timeline,
    this.readers = const [],
    required this.isHoverNotifier,
    required this.listHorizontalActionMenu,
    required this.maxWidth,
    this.onMenuAction,
    this.menuChildren,
    this.focusNode,
    required this.listActions,
    this.onToggleEmojiReaction,
    this.onPickEmojiReaction,
    this.onReply,
    this.onStartThread,
    this.onMoveToThread,
    this.inThread = false,
    this.onEdit,
    this.onDelete,
    this.onForward,
    this.onCopy,
    this.onCopyLink,
    this.onReport,
    this.onLongPressMessage,
    this.onPin,
    this.saveToDownload,
    this.saveToGallery,
    this.onForwardAlbum,
    this.onSaveAlbumToGallery,
    this.onDeleteAlbum,
    this.onReportAlbum,
    this.onSelectAlbum,
    this.onCopyAlbumCaption,
    this.onToggleAlbumReaction,
    this.onTapMoreButton,
    this.recentEmojiFuture,
    this.onRetryTextMessage,
    this.threadCard,
  });

  /// [members] when every one of them is sent; else null, so the album menu
  /// is not offered while an image is still uploading.
  @visibleForTesting
  static List<Event>? sentAlbumMembersOf(List<Event>? members) {
    if (members == null || members.any((member) => !member.status.isSent)) {
      return null;
    }
    return members;
  }

  /// The menu of an album: it acts on the whole album, as one message. The
  /// caption sits on the last image, so Copy and Edit need one there.
  @visibleForTesting
  static List<MessageContextMenuAction> albumContextMenuOf(
    List<Event> members, {
    required bool canReply,
    required bool canReport,
    required bool canEditCaption,
    bool canStartThread = false,
  }) {
    final hasCaption = members.last.isCaptionModeOrReply();
    return [
      if (canReply) MessageContextMenuAction.reply,
      if (canStartThread) MessageContextMenuAction.startThread,
      MessageContextMenuAction.forward,
      if (hasCaption) MessageContextMenuAction.copy,
      if (canReport) MessageContextMenuAction.report,
      if (hasCaption && canEditCaption) MessageContextMenuAction.edit,
      MessageContextMenuAction.select,
      MessageContextMenuAction.selectAll,
      MessageContextMenuAction.pin,
      if (offersSeenBy(members.last)) MessageContextMenuAction.seenBy,
      if (PlatformInfos.isMobile) MessageContextMenuAction.saveToGallery,
      if (members.every((member) => member.canDelete))
        MessageContextMenuAction.delete,
    ];
  }

  static bool offersEditHistory(Event event, Timeline timeline) =>
      !event.redacted &&
      event.hasAggregatedEvents(timeline, RelationshipTypes.edit);

  static bool showsTimeOverText(Event event) =>
      !PollEventTypes.starts.contains(event.type) &&
      {
        MessageTypes.Text,
        MessageTypes.BadEncrypted,
      }.contains(event.messageType);

  static bool offersSeenBy(Event event) =>
      !event.room.isDirectChat && event.status.isSent;

  static List<String> newestLoadedEventIdsOf(Timeline timeline) =>
      timeline.allowNewEvent
      ? [for (final event in timeline.events) event.eventId]
      : const [];

  @visibleForTesting
  static List<MessageContextMenuAction> singleMessageContextMenuOf(
    Event event, {
    required bool canReply,
    required bool canStartThread,
    required bool canMoveToThread,
    required bool canEdit,
    required bool canSeeEditHistory,
    required bool canTranslate,
    required bool isSaved,
    required bool canSeeSeenBy,
  }) => [
    if (canReply) MessageContextMenuAction.reply,
    if (canStartThread) MessageContextMenuAction.startThread,
    if (canMoveToThread) MessageContextMenuAction.moveToThread,
    MessageContextMenuAction.forward,
    MessageContextMenuAction.copy,
    if (event.showsCopyLink(isMobile: PlatformInfos.isMobile))
      MessageContextMenuAction.copyLink,
    if (canTranslate) MessageContextMenuAction.translate,
    if (event.room.canReportContent) MessageContextMenuAction.report,
    if (canEdit) MessageContextMenuAction.edit,
    if (canSeeEditHistory) MessageContextMenuAction.editHistory,
    MessageContextMenuAction.select,
    MessageContextMenuAction.pin,
    if (event.status.isSent && !event.redacted)
      isSaved ? MessageContextMenuAction.unsave : MessageContextMenuAction.save,
    if (canSeeSeenBy) MessageContextMenuAction.seenBy,
    if (PlatformInfos.isAndroid) ...[
      if (event.hasAttachment && !event.isVideoOrImage)
        MessageContextMenuAction.saveToDownload,
    ],
    if (PlatformInfos.isIOS &&
        event.messageType == MessageTypes.Audio &&
        event.hasAttachment)
      MessageContextMenuAction.saveToDownload,
    if (event.isVideoOrImage && PlatformInfos.isMobile)
      MessageContextMenuAction.saveToGallery,
    if (event.canDelete) MessageContextMenuAction.delete,
  ];

  @visibleForTesting
  static bool canTranslateOf(
    Event displayEvent, {
    required bool isDriveConfigured,
    required ScribeRoom? scribeRoom,
  }) =>
      isDriveConfigured &&
      scribeRoom?.offersScribe == true &&
      displayEvent.translatableMessage.isTranslatable;

  @override
  ConsumerState<MessageContentWithTimestampBuilder> createState() =>
      _MessageContentWithTimestampBuilderState();
}

class _MessageContentWithTimestampBuilderState
    extends ConsumerState<MessageContentWithTimestampBuilder>
    with TwakeContextMenuMixin {
  final ValueNotifier<bool> _displayEmojiPicker = ValueNotifier(false);
  final ResponsiveUtils _responsiveUtils = getIt.get<ResponsiveUtils>();
  bool someHorizontalActionHidden = false;

  /// The album image under the finger, so that a long-press on an album opens
  /// the menu of that image and not of the leader.
  Event? _pressedAlbumMember;

  Event _pressedOr(Event event) => _pressedAlbumMember ?? event;

  Widget _trackAlbumPress(Widget child) => Listener(
    onPointerUp: (_) => _pressedAlbumMember = null,
    onPointerCancel: (_) => _pressedAlbumMember = null,
    child: MediaAlbumPressScope<Event>(
      onPressed: (event) => _pressedAlbumMember = event,
      child: child,
    ),
  );

  /// [album]: the sent images of the album this bubble leads, read when the
  /// menu opens; null for a single message.
  List<MessageContextMenuAction> _messageContextMenu(
    Event event,
    List<Event>? album,
  ) {
    if (album == null) return _singleMessageContextMenu(event);
    return MessageContentWithTimestampBuilder.albumContextMenuOf(
      album,
      canReply: ThreadRules.canQuoteReply(event),
      canReport: event.room.canReportContent,
      canEditCaption: album.last.canEditEvents(widget.matrixState),
      canStartThread: widget.onStartThread != null,
    ).withSaveToDrive(album.any(_canSaveToDrive));
  }

  List<MessageContextMenuAction> _singleMessageContextMenu(Event event) =>
      PollEventTypes.starts.contains(event.type)
      ? _pollContextMenu(event)
      : MessageContentWithTimestampBuilder.singleMessageContextMenuOf(
          event,
          canReply: ThreadRules.canQuoteReply(event),
          canStartThread: widget.onStartThread != null,
          canMoveToThread: widget.onMoveToThread != null,
          canEdit: event.canEditEvents(widget.matrixState),
          canSeeEditHistory:
              MessageContentWithTimestampBuilder.offersEditHistory(
                event,
                widget.timeline,
              ),
          canTranslate: _canTranslate(event),
          isSaved: _isSaved(event),
          canSeeSeenBy: MessageContentWithTimestampBuilder.offersSeenBy(event),
        ).withSaveToDrive(_canSaveToDrive(event));

  List<MessageContextMenuAction> _pollContextMenu(Event event) => [
    if (ThreadRules.canQuoteReply(event)) MessageContextMenuAction.reply,
    if (const EndPollFlow().canEnd(ref, _pollRefOf(event)))
      MessageContextMenuAction.endPoll,
    if (event.room.canReportContent) MessageContextMenuAction.report,
    MessageContextMenuAction.select,
    MessageContextMenuAction.pin,
    if (event.status.isSent && !event.redacted)
      _isSaved(event)
          ? MessageContextMenuAction.unsave
          : MessageContextMenuAction.save,
    if (event.canDelete) MessageContextMenuAction.delete,
  ];

  bool _canSaveToDrive(Event event) =>
      PlatformInfos.isMobile &&
      event.hasAttachment &&
      event.type != EventTypes.Sticker &&
      ref.read(driveConfigProvider).isEnabled;

  PollRef _pollRefOf(Event event) =>
      PollRef(roomId: event.room.id, pollEventId: event.eventId);

  bool _canTranslate(Event event) {
    final displayEvent = event.getDisplayEventWithoutEditEvent(widget.timeline);
    if (!displayEvent.translatableMessage.isTranslatable) return false;
    final isDriveConfigured = ref.read(driveConfigProvider).isEnabled;
    return MessageContentWithTimestampBuilder.canTranslateOf(
      displayEvent,
      isDriveConfigured: isDriveConfigured,
      scribeRoom: isDriveConfigured
          ? ref.read(scribeRoomProvider(event.room.id)).value
          : null,
    );
  }

  void _watchTranslationAvailability() {
    final isDriveConfigured = ref.watch(
      driveConfigProvider.select((config) => config.isEnabled),
    );
    if (isDriveConfigured) ref.watch(scribeRoomProvider(widget.event.room.id));
  }

  bool _isSaved(Event event) => ref
      .read(savedMessagesRepositoryProvider)
      .readSavedMessages()
      .any(
        (saved) =>
            saved.isMessage(roomId: event.room.id, eventId: event.eventId),
      );

  Future<void> _setSaved(
    BuildContext context,
    Event event, {
    required bool isSaved,
  }) async {
    if (!mounted) return;
    final setMessageSaved = ref.read(setMessageSavedUseCaseProvider);
    try {
      await setMessageSaved.execute(
        roomId: event.room.id,
        eventId: event.eventId,
        isSaved: isSaved,
      );
    } on SavedMessagesException {
      if (!context.mounted) return;
      TwakeSnackBar.showError(
        context,
        L10n.of(context)!.oopsSomethingWentWrong,
        onRetry: () => _setSaved(context, event, isSaved: isSaved),
      );
    }
  }

  // TODO: [transitional]
  final UploadManager _uploadManager = getIt.get<UploadManager>();

  // A failed upload has no `url` yet, so `hasAttachment` is false.
  static const _uploadedMessageTypes = {
    MessageTypes.Image,
    MessageTypes.Video,
    MessageTypes.File,
  };

  List<MessageContextMenuAction> _errorMessageContextMenu(Event event) => [
    if (_uploadedMessageTypes.contains(event.messageType) ||
        PollEventTypes.starts.contains(event.type))
      MessageContextMenuAction.trySendAgain,
    if (event.isCopyable) MessageContextMenuAction.copy,
    if (event.canDelete) MessageContextMenuAction.delete,
  ];

  @override
  void dispose() {
    _displayEmojiPicker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The helpers read these: some also build the preview of a dialog.
    ref.watch(alignOwnMessagesRightProvider);
    ref.watch(
      displayPreferencesProvider.select((preferences) => preferences.seenStyle),
    );
    if (widget.event
        .getDisplayEventWithoutEditEvent(widget.timeline)
        .translatableMessage
        .isTranslatable) {
      _watchTranslationAvailability();
    }
    final displayTime =
        widget.event.type == EventTypes.RoomCreate ||
        widget.nextEvent == null ||
        !widget.event.originServerTs.sameEnvironment(
          widget.nextEvent!.originServerTs,
        );

    final timelineText =
        MessageContentWithTimestampBuilder.showsTimeOverText(widget.event) ||
        context.albumHasCaptionOrReply(widget.event);

    return _trackAlbumPress(
      MultiPlatformSelectionMode(
        event: widget.event,
        isClickable: _responsiveUtils.isMobile(context),
        // In select mode, a long press beside the bubble toggles the selection.
        behavior: widget.selectMode ? null : HitTestBehavior.opaque,
        onLongPress: widget.event.redacted
            ? null
            : widget.event.status.isError
            ? (event) => _handleErrorMessageLongPress(
                context,
                _pressedOr(event),
                timelineText: timelineText,
              )
            : !widget.event.status.isError && !widget.event.status.isSending
            ? (event) => _handleAvailableMessageLongPress(
                context,
                _pressedOr(event),
                timelineText: timelineText,
              )
            : null,
        child: Align(
          alignment: MessageStyle.messageAlignmentGeometry(
            widget.event,
            ref.read(alignOwnMessagesRightProvider),
          ),
          child: _messageContentWithTimestampBuilder(
            context: context,
            displayTime: displayTime,
            timelineText: timelineText,
          ),
        ),
      ),
    );
  }

  Widget _messageContentWithTimestampBuilder({
    required BuildContext context,
    required bool displayTime,
    required bool timelineText,
  }) {
    final alignOwnRight = ref.read(alignOwnMessagesRightProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MessageStyle.messageAlignment(
        widget.event,
        alignOwnRight,
      ),
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (widget.event.shouldDisplayContextMenuInLeftBubble(alignOwnRight) &&
            !_responsiveUtils.isMobile(context) &&
            !widget.event.redacted)
          _menuActionsRowBuilder(context, isReversed: true),
        TwakeContextMenuArea(
          builder: widget.menuChildren != null
              ? (context) => widget.menuChildren!.call(context)
              : null,
          listActions: widget.listActions,
          child: Container(
            alignment: MessageStyle.messageAlignmentGeometry(
              widget.event,
              alignOwnRight,
            ),
            padding: MessageStyle.paddingMessageContainer(
              displayTime,
              context,
              widget.nextEvent,
              widget.event,
              widget.selected,
            ),
            child: _messageBuilder(
              context: context,
              timelineText: timelineText,
            ),
          ),
        ),
        if (widget.event.shouldDisplayContextMenuInRightBubble(alignOwnRight) &&
            !_responsiveUtils.isMobile(context) &&
            !widget.event.redacted)
          _menuActionsRowBuilder(context),
      ],
    );
  }

  Widget _buildHeroPreviewMessage({
    required List<Event>? albumMembers,
    required String keyPrefix,
    required bool timelineText,
  }) {
    return Material(
      color: Colors.transparent,
      child: SelectionArea(
        child: _withAlbumScope(
          albumMembers,
          Builder(
            builder: (context) => _messageBuilder(
              key: ValueKey(
                '$keyPrefix%${DateTime.now().millisecondsSinceEpoch}',
              ),
              context: context,
              timelineText: timelineText,
            ),
          ),
        ),
      ),
    );
  }

  /// The dialog route sits above the album scope of the list, so the preview
  /// gets the [members] read from the bubble before the route opened.
  Widget _withAlbumScope(List<Event>? members, Widget preview) {
    if (members == null) return preview;
    return MediaAlbumScope<Event>(
      members: members,
      idOf: mediaAlbumEventId,
      child: preview,
    );
  }

  /// Opens the hero emoji reaction dialog for available messages.
  Future<void> _handleAvailableMessageLongPress(
    BuildContext context,
    Event event, {
    required bool timelineText,
  }) async {
    // for pin screen
    if (widget.onLongPressMessage != null) {
      widget.onLongPressMessage?.call(event);
      return;
    }
    // for chat screen
    widget.onDisplayEmojiReaction?.call();
    _displayEmojiPicker.value = false;
    final albumMembers = context.albumMembersFor(widget.event);
    final album = MessageContentWithTimestampBuilder.sentAlbumMembersOf(
      albumMembers,
    );
    // An album is one message: its menu belongs to the first image once
    // every image is sent, and its reactions to all its images, as on the
    // chips; [event] is the pressed image, kept for Select.
    final menuEvent = album?.first ?? event;
    await Navigator.of(context)
        .push(
          HeroDialogRoute(
            builder: (context) => MessageReactionDialog(
              event: menuEvent,
              timeline: widget.timeline,
              displayEmojiPicker: _displayEmojiPicker,
              dialogSafeAreaKey:
                  MessageContentWithTimestampBuilder.dialogSafeAreaKey,
              messageWidget: _buildHeroPreviewMessage(
                albumMembers: albumMembers,
                keyPrefix: 'PreviewReactionWidgetKey',
                timelineText: timelineText,
              ),
              emojiPickerBuilder: _emojiPickerBuilder,
              messageContextMenu: (event) => _messageContextMenu(event, album),
              themeContextMenu: _themeContextMenu,
              iconContextMenu: _iconContextMenu,
              onToggleEmojiReaction: (emoji, event) =>
                  _toggleReaction(emoji, event, albumMembers),
              albumEvents: albumMembers,
            ),
          ),
        )
        .then((result) {
          _handleMenuResult(context, result, event, album: album);
          widget.onHideEmojiReaction?.call();
        });
  }

  /// Opens the hero dialog for error messages (no emoji reactions).
  Future<void> _handleErrorMessageLongPress(
    BuildContext context,
    Event event, {
    required bool timelineText,
  }) async {
    widget.onDisplayEmojiReaction?.call();
    _displayEmojiPicker.value = false;
    final albumMembers = context.albumMembersFor(widget.event);
    await Navigator.of(context)
        .push(
          HeroDialogRoute(
            builder: (context) => MessageReactionDialog(
              event: event,
              timeline: widget.timeline,
              displayEmojiPicker: _displayEmojiPicker,
              dialogSafeAreaKey:
                  MessageContentWithTimestampBuilder.dialogSafeAreaKey,
              showReactions: false,
              messageWidget: _buildHeroPreviewMessage(
                albumMembers: albumMembers,
                keyPrefix: 'PreviewErrorWidgetKey',
                timelineText: timelineText,
              ),
              emojiPickerBuilder: _emojiPickerBuilder,
              messageContextMenu: _errorMessageContextMenu,
              themeContextMenu: _themeContextMenu,
              iconContextMenu: _iconContextMenu,
            ),
          ),
        )
        .then((result) {
          _handleResultFromHeroPage(context, result, event);
          widget.onHideEmojiReaction?.call();
        });
  }

  Future<void> _showEditHistory(BuildContext context, Event event) {
    final getEditHistory = ref.read(getEditHistoryUseCaseProvider);
    final original = MessageVersion(
      body: event.calcUnlocalizedBody(hideReply: true, plaintextBody: true),
      sentAt: event.originServerTs,
      senderId: event.senderId,
    );
    return EditHistorySheet.show(
      context,
      loadVersions: () => getEditHistory.execute(
        roomId: event.room.id,
        eventId: event.eventId,
        original: original,
      ),
    );
  }

  Future<void> _showSeenBy(BuildContext context, Event event) {
    final getMessageReaders = ref.read(getMessageReadersUseCaseProvider);
    final message = SeenByMessage(
      roomId: event.room.id,
      eventId: event.eventId,
      senderId: event.senderId,
      threadRootId: event.threadRootId,
    );
    return SeenBySheet.show(
      context,
      loadReaders: () => getMessageReaders.execute(
        message,
        loadedEventIdsNewestFirst:
            MessageContentWithTimestampBuilder.newestLoadedEventIdsOf(
              widget.timeline,
            ),
      ),
    );
  }

  void _trySendAgain(BuildContext context, Event event) {
    if (PollEventTypes.starts.contains(event.type)) {
      unawaited(_resendPoll(context, event));
    } else {
      _retryUpload(context, event);
    }
  }

  Future<void> _resendPoll(BuildContext context, Event event) async {
    String? sentEventId;
    try {
      sentEventId = await event.room.sendEvent(
        event.content,
        type: event.type,
        txid: event.transactionId ?? event.eventId,
      );
    } on Exception catch (e) {
      Logs().w('MessageContentWithTimestampBuilder::resendPoll', e);
    }
    if (sentEventId != null || !context.mounted) return;
    TwakeSnackBar.show(context, L10n.of(context)!.pollStartFailed);
  }

  Future<void> _retryUpload(BuildContext context, Event event) async {
    final result = await _uploadManager.retryUpload(event);
    if (!context.mounted) return;
    if (result == RetryUploadResult.fileDataUnavailable) {
      TwakeSnackBar.show(context, L10n.of(context)!.messageCannotBeResent);
    }
  }

  void _handleResultFromHeroPage(
    BuildContext context,
    dynamic result,
    Event event, {
    List<Event>? album,
  }) {
    if (result is String && album != null) {
      _handleAlbumResult(context, result, album, pressed: event);
    } else if (result is String) {
      switch (result) {
        case 'reply':
          widget.onReply?.call(event);
          break;
        case 'startThread':
          widget.onStartThread?.call(widget.event);
          break;
        case 'moveToThread':
          widget.onMoveToThread?.call(event);
          break;
        case 'forward':
          widget.onForward?.call(event);
          break;
        case 'copy':
          widget.onCopy?.call(event);
          break;
        case 'copyLink':
          widget.onCopyLink?.call(event);
          break;
        case 'translate':
          unawaited(_translate(context, event));
          break;
        case 'report':
          widget.onReport?.call(event);
          break;
        case 'select':
          widget.onSelect?.call(event);
          break;
        case 'pin':
          widget.onPin?.call(event);
          break;
        case 'save':
          unawaited(_setSaved(context, event, isSaved: true));
          break;
        case 'unsave':
          unawaited(_setSaved(context, event, isSaved: false));
          break;
        case 'saveToDownload':
          widget.saveToDownload?.call(event);
          break;
        case 'saveToGallery':
          widget.saveToGallery?.call(event);
          break;
        case 'edit':
          widget.onEdit?.call(event);
          break;
        case 'editHistory':
          unawaited(_showEditHistory(context, event));
          break;
        case 'seenBy':
          unawaited(_showSeenBy(context, event));
          break;
        case 'delete':
          widget.onDelete?.call(context, event);
          break;
        case 'trySendAgain':
          _trySendAgain(context, event);
          break;
        case 'endPoll':
          unawaited(const EndPollFlow().run(context, ref, _pollRefOf(event)));
          break;
      }
    }
    widget.onHideEmojiReaction?.call();
  }

  void _handleMenuResult(
    BuildContext context,
    Object? result,
    Event event, {
    List<Event>? album,
  }) {
    if (result != MessageContextMenuAction.saveToDrive.name) {
      return _handleResultFromHeroPage(context, result, event, album: album);
    }
    _saveToDrive(album == null ? [event] : _albumFilesToSave(album, event));
  }

  Iterable<Event> _albumFilesToSave(List<Event> album, Event pressed) =>
      const AlbumMenuTargets()
          .of(MessageContextMenuAction.saveToDrive, album, pressed: pressed)
          .where(_canSaveToDrive);

  void _saveToDrive(Iterable<Event> events) {
    if (!mounted) return;
    final controller = ref.read(driveSaveControllerProvider.notifier);
    for (final event in events) {
      unawaited(_saveOneToDrive(controller, event));
    }
  }

  Future<void> _saveOneToDrive(
    DriveSaveController controller,
    Event event,
  ) async {
    try {
      await controller.save(event.driveAttachment);
    } on Exception catch (e, s) {
      Logs().e('MessageContentWithTimestampBuilder::_saveToDrive', e, s);
    }
  }

  Future<void> _translate(BuildContext context, Event event) async {
    final room = ref.read(scribeRoomProvider(event.room.id)).value;
    if (room == null) return;
    final language = await TranslationLanguageSheet.show(
      context,
      encryptionNotice: const TranslationEncryptionNotice().of(
        L10n.of(context)!,
        room,
        host: ref.read(driveSessionProvider)?.platformUrl.host,
      ),
    );
    if (language == null || !context.mounted) return;
    try {
      await ref
          .read(messageTranslationControllerProvider(event.room.id).notifier)
          .translate(
            room: room,
            message: event
                .getDisplayEventWithoutEditEvent(widget.timeline)
                .translatableMessage,
            language: language,
          );
    } on Exception catch (e) {
      Logs().w('MessageTranslation::translate', e);
      if (!context.mounted) return;
      final message = const TranslationFailureMessage().of(
        L10n.of(context)!,
        e,
      );
      if (message != null) TwakeSnackBar.show(context, message);
    }
  }

  /// Routes a menu result of an album to the images [AlbumMenuTargets]
  /// picks for it.
  void _handleAlbumResult(
    BuildContext context,
    String result,
    List<Event> album, {
    required Event pressed,
  }) {
    final action = MessageContextMenuAction.values.asNameMap()[result];
    if (action == null) return;
    final targets = const AlbumMenuTargets().of(
      action,
      album,
      pressed: pressed,
    );
    switch (action) {
      case MessageContextMenuAction.reply:
        widget.onReply?.call(targets.single);
      case MessageContextMenuAction.pin:
        widget.onPin?.call(targets.single);
      case MessageContextMenuAction.copy:
        widget.onCopyAlbumCaption?.call(targets.single);
      case MessageContextMenuAction.edit:
        widget.onEdit?.call(targets.single);
      case MessageContextMenuAction.select:
        widget.onSelect?.call(targets.single);
      case MessageContextMenuAction.selectAll:
        widget.onSelectAlbum?.call(targets);
      case MessageContextMenuAction.forward:
        widget.onForwardAlbum?.call(targets);
      case MessageContextMenuAction.report:
        widget.onReportAlbum?.call(targets);
      case MessageContextMenuAction.saveToGallery:
        widget.onSaveAlbumToGallery?.call(targets);
      case MessageContextMenuAction.delete:
        widget.onDeleteAlbum?.call(context, targets);
      case MessageContextMenuAction.startThread:
        widget.onStartThread?.call(targets.single);
      case MessageContextMenuAction.seenBy:
        unawaited(_showSeenBy(context, targets.single));
      case MessageContextMenuAction.copyLink ||
          MessageContextMenuAction.saveToDrive ||
          MessageContextMenuAction.moveToThread ||
          MessageContextMenuAction.editHistory ||
          MessageContextMenuAction.save ||
          MessageContextMenuAction.unsave ||
          MessageContextMenuAction.translate ||
          MessageContextMenuAction.saveToDownload ||
          MessageContextMenuAction.trySendAgain ||
          MessageContextMenuAction.endPoll:
        break;
    }
  }

  Widget _emojiPickerBuilder({
    required EmojiData emojiData,
    required Event? myReaction,
    required Event event,
    required dynamic relatesTo,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return AnimatedOpacity(
      opacity: 1.0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: Container(
        width: 326,
        height: 360,
        padding: const .all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(24),
        ),
        child: EmojiPicker(
          emojiData: emojiData,
          recentEmoji: widget.recentEmojiFuture,
          configuration: EmojiPickerConfiguration(
            emojiStyle: textTheme.headlineLarge!,
            searchEmptyTextStyle: textTheme.labelMedium!.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            searchEmptyWidget: SvgPicture.asset(
              Assets.images.searchEmojiEmpty.path,
            ),
            searchFocusNode: FocusNode(),
            showRecentTab: true,
          ),
          itemBuilder: (context, emojiId, emoji, callback) {
            return MouseRegion(
              onHover: (_) {},
              child: EmojiItem(
                onTap: () {
                  callback(emojiId, emoji);
                },
                emoji: emoji,
                textStyle: textTheme.headlineLarge!,
              ),
            );
          },
          onEmojiSelected: (emojiId, emoji) =>
              _handleEmojiSelectionFromEmojiPicker(emoji: emoji, event: event),
        ),
      ),
    );
  }

  Widget _messageBuilder({
    Key? key,
    required BuildContext context,
    required bool timelineText,
  }) {
    final reactionEvents = _eventsWithReactions(context);
    final hasReactionEvent = reactionEvents.isNotEmpty;

    final isDisplayOnlyEmoji = widget.event.isDisplayOnlyEmoji(widget.timeline);
    // The tail is shown on the last bubble of a same-sender group. A group
    // ends below when the sender changes or a date separator breaks it
    // (see [Event.isSameSenderWith]).
    final hasSameSenderBelow = !widget.event.isSameSenderWith(
      widget.previousEvent,
    );
    final showTail = !isDisplayOnlyEmoji && !hasSameSenderBelow;
    final alignOwnMessageRight = widget.event
        .shouldAlignOwnMessageInDifferentSide(
          ref.read(alignOwnMessagesRightProvider),
        );
    final tailDirection = showTail
        ? (alignOwnMessageRight
              ? BubbleTailDirection.right
              : BubbleTailDirection.left)
        : BubbleTailDirection.none;
    final showDisplayName = !_hideDisplayName(context);
    // Media without caption/reply uses the tighter media padding
    final isMediaOnly =
        widget.event.isVideoOrImage && !timelineText && !showDisplayName;
    final bubbleContentType = isMediaOnly
        ? BubbleContentType.mediaOnly
        : BubbleContentType.other;
    final bubbleConstraints = BoxConstraints(
      maxWidth: MessageStyle.messageBubbleWidth(
        context,
        event: widget.event,
        maxWidthScreen: widget.maxWidth,
      ),
    );
    final card = widget.threadCard;
    // The thread row runs edge to edge: the bubble keeps no padding of its
    // own then, and its body brings the padding the bubble would give.
    final bubblePadding = isMediaOnly
        ? kBubbleMediaContentPadding
        : kBubbleContentPadding;
    final messageContent = MessageContentBuilder(
      event: widget.event,
      timeline: widget.timeline,
      onSelect: widget.onSelect,
      nextEvent: widget.nextEvent,
      selectMode: widget.selectMode,
      onRetryTextMessage: widget.onRetryTextMessage,
      inThread: widget.inThread,
      hasTimeBelow: card != null && timelineText,
    );
    final body = widget.event.isForwarded
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: isMediaOnly
                    ? MessageStyle.paddingForwardedLabelOverMedia
                    : EdgeInsets.zero,
                child: const ForwardedLabel(),
              ),
              messageContent,
            ],
          )
        : messageContent;
    // With a thread row, the time goes above it, not over the text.
    final time =
        widget.event.isReplyEventWithAudio() || (card != null && !timelineText)
        ? null
        : OptionalSelectionContainerDisabled(
            isEnabled: PlatformInfos.isDesktop,
            child: Padding(
              padding: MessageStyle.paddingMessageTime,
              child: Text.rich(
                WidgetSpan(
                  child: MessageTime(
                    timelineOverlayMessage: context.albumTimelineOverlayFor(
                      widget.event,
                    ),
                    room: widget.event.room,
                    event: widget.event,
                    showSeenIcon: widget.event.isOwnMessage,
                    timeline: widget.timeline,
                    onRetryTextMessage: widget.onRetryTextMessage,
                  ),
                ),
              ),
            ),
          );
    final displayName = showDisplayName
        ? OptionalSelectionContainerDisabled(
            isEnabled: PlatformInfos.isDesktop,
            child: DisplayNameWidget(event: widget.event),
          )
        : null;
    // Fit-content: the bubble widens to the whole thread row, up to the widest
    // bubble. The row is edge to edge, under the time.
    final bubbleContent = card != null
        ? WidthMatchedFooter(
            body: Padding(
              padding: bubblePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [?displayName, body],
              ),
            ),
            footer: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (time != null)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: bubblePadding.horizontal / 2,
                      ),
                      child: time,
                    ),
                  ),
                card,
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ?displayName,
              OptionalStack(
                isEnabled: timelineText,
                alignment: AlignmentDirectional.bottomEnd,
                children: [body, ?time],
              ),
            ],
          );

    final reactions = hasReactionEvent
        ? OptionalSelectionContainerDisabled(
            isEnabled: PlatformInfos.isDesktop,
            child: _reactionsOf(context),
          )
        : null;

    if (isDisplayOnlyEmoji) {
      return _withNotSentReason(
        _withReaders(
          MessageBubble.plain(
            key: key,
            constraints: bubbleConstraints,
            isAlignedToEnd: alignOwnMessageRight,
            reactions: reactions,
            child: bubbleContent,
          ),
          alignEnd: alignOwnMessageRight,
        ),
        alignEnd: alignOwnMessageRight,
        maxWidth: bubbleConstraints.maxWidth,
      );
    }
    final bubble = _withNotSentReason(
      _withReaders(
        MessageBubble(
          key: key,
          isOwnMessage: widget.event.isOwnMessage,
          color: MessageStyle.bubbleColor(context, widget.event.isOwnMessage),
          tailDirection: tailDirection,
          contentType: bubbleContentType,
          padding: card != null ? EdgeInsets.zero : null,
          constraints: bubbleConstraints,
          isAlignedToEnd: alignOwnMessageRight,
          reactions: reactions,
          child: bubbleContent,
        ),
        alignEnd: alignOwnMessageRight,
      ),
      alignEnd: alignOwnMessageRight,
      maxWidth: bubbleConstraints.maxWidth,
    );
    if (!widget.event.isReplyEvent()) return bubble;

    final alignment = alignOwnMessageRight
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    return ReplyColumn(
      crossAxisAlignment: alignment,
      children: [
        ConstrainedBox(
          constraints: bubbleConstraints,
          child: ReplyContentWidget(
            event: widget.event,
            timeline: widget.timeline,
            scrollToEventId: widget.scrollToEventId,
            alignment: alignment,
          ),
        ),
        bubble,
      ],
    );
  }

  /// [bubble], with under it why this own text was not sent.
  Widget _withNotSentReason(
    Widget bubble, {
    required bool alignEnd,
    required double maxWidth,
  }) {
    if (!widget.event.isRefusedOwnText) return bubble;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        bubble,
        Padding(
          padding: MessageStyle.paddingSeenReaders,
          child: MessageNotSentReason(maxWidth: maxWidth),
        ),
      ],
    );
  }

  /// [bubble], with under it who stopped reading at this own message, in the
  /// seen style chosen (the ticks are in the time of the bubble).
  Widget _withReaders(Widget bubble, {required bool alignEnd}) {
    final style = ref.read(
      displayPreferencesProvider.select((preferences) => preferences.seenStyle),
    );
    if (style == SeenStyle.ticks || !widget.event.isOwnMessage) return bubble;
    final readers = widget.readers;
    if (readers.isEmpty) return bubble;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        bubble,
        Padding(
          padding: MessageStyle.paddingSeenReaders,
          child: SeenReaders(
            style: style,
            readers: [
              for (final user in readers)
                (name: user.calcDisplayname(), avatar: user.avatarUrl),
            ],
          ),
        ),
      ],
    );
  }

  /// The events of this bubble that have reactions: every image of an album,
  /// so that a reaction on any of them is drawn.
  List<Event> _eventsWithReactions(BuildContext context) => [
    for (final event in context.albumEventsOf(widget.event))
      if (event.hasReactionEvent(timeline: widget.timeline)) event,
  ];

  /// One list for the bubble. An album merges the chips of its images by
  /// emoji, and a new reaction goes to its first image, as on Telegram.
  Widget _reactionsOf(BuildContext context) => MessageReactions(
    widget.event,
    widget.timeline,
    albumEvents: context.albumMembersFor(widget.event),
  );

  bool _hideDisplayName(BuildContext context) {
    return widget.event.hideDisplayName(
      widget.nextEvent,
      isMobile: _responsiveUtils.isMobile(context),
      alignOwnRight: ref.read(alignOwnMessagesRightProvider),
    );
  }

  Future<void> _handleEmojiSelectionFromEmojiPicker({
    required String emoji,
    required Event event,
  }) async {
    final album = context.albumMembersFor(widget.event);
    Navigator.of(context).pop();
    await _toggleReaction(emoji, event, album);
  }

  /// An album has one reaction per user, wherever it is: the picker looks
  /// at every image, as the merged chips do.
  Future<void> _toggleReaction(
    String emoji,
    Event event,
    List<Event>? album,
  ) async {
    final toggleAlbum = widget.onToggleAlbumReaction;
    if (album == null || toggleAlbum == null) {
      return widget.onToggleEmojiReaction?.call(emoji, event);
    }
    return toggleAlbum(emoji, album);
  }

  Widget _menuActionsRowBuilder(
    BuildContext context, {
    bool isReversed = false,
  }) {
    final listHorizontalActionMenu = isReversed
        ? widget.listHorizontalActionMenu.reversed.toList()
        : widget.listHorizontalActionMenu;
    return Flexible(
      child: ValueListenableBuilder(
        valueListenable: widget.isHoverNotifier,
        builder: (context, isHover, child) {
          if (isHover != null &&
              isHover == widget.event.eventId &&
              !widget.event.redacted) {
            return child!;
          }
          return const SizedBox.shrink();
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: .circular(24),
          ),
          alignment: isReversed
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          padding: isReversed
              ? const EdgeInsetsDirectional.only(end: 8)
              : const EdgeInsetsDirectional.only(start: 8),
          child: OverflowView.flexible(
            reverse: !isReversed,
            spacing: 8,
            builder: (context, remainingItemCount) {
              someHorizontalActionHidden = remainingItemCount != 0;
              return const SizedBox();
            },
            children: listHorizontalActionMenu.map((item) {
              return TwakeIconButton(
                onTapDown: (tapDownDetails) {
                  if (someHorizontalActionHidden &&
                      item.action == ChatHorizontalActionMenu.more) {
                    return widget.onTapMoreButton?.call(
                      context,
                      widget.event,
                      tapDownDetails,
                      widget.maxWidth,
                    );
                  }
                  widget.onMenuAction?.call(
                    context,
                    item.action,
                    widget.event,
                    tapDownDetails,
                  );
                },
                icon: item.action.getIcon(),
                imagePath: item.action.getImagePath(),
                padding: const EdgeInsets.symmetric(
                  horizontal: LinagoraSpacing.base,
                ),
                tooltip: item.action.getTitle(context),
                preferBelow: false,
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  PullDownMenuItemTheme _themeContextMenu(MessageContextMenuAction action) =>
      MessagePullDownMenu.itemTheme(
        context,
        isDestructive: action == MessageContextMenuAction.delete,
      );

  Widget? _iconContextMenu(Event event, MessageContextMenuAction item) {
    return item.imagePath(event) != null
        ? SvgPicture.asset(
            item.imagePath(event) ?? '',
            width: 24,
            height: 24,
            colorFilter: _iconColorFilter(item),
          )
        : null;
  }

  ColorFilter? _iconColorFilter(MessageContextMenuAction item) =>
      item.keepsImageColors
      ? null
      : ColorFilter.mode(
          Theme.of(context).colorScheme.onSurface,
          BlendMode.srcIn,
        );
}
