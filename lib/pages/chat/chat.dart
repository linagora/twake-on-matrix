import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart' show AudioRecorder;
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/task_event_extension.dart';
import 'package:twake_chat/providers/can_create_tasks_provider.dart';
import 'package:twake_chat/pages/tasks/create_task_flow.dart';
import 'package:twake_chat/domain/tasks/policy/task_draft_policy.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';
import 'package:twake_chat/pages/assistant/assistant_commands_mixin.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.provider.dart';
import 'package:twake_chat/pages/translation/message_translation_controller.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_read_marker.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/sync_update_extension.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/matrix_events/event_visibility_resolver.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_events.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_send_target.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_summary.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';
import 'package:twake_chat/pages/chat/schedule/providers/schedule_message_controller.dart';
import 'package:twake_chat/pages/chat/schedule/schedule_message_picker.dart';
import 'package:twake_chat/pages/chat/schedule/states/schedule_message_state.dart';
import 'package:twake_chat/pages/chat/schedule/scheduled_message_error_text.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/room_scheduled_messages_provider.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/pages/chat/thread/thread_timeline_controller.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';
import 'dart:async';

import 'package:twake_chat/utils/matrix_sdk_extensions/deleted_chat_extension.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_limit_source.provider.dart';
import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:collection/collection.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/presentation/extensions/contact/unified_contact_extension.dart';
import 'package:debounce_throttle/debounce_throttle.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:equatable/equatable.dart';
import 'package:twake_chat/data/memory/mxc_image_cache_manager.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/matrix_events/event_type_rules.dart';
import 'package:twake_chat/domain/media_album/policy/media_batch_stamp.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/room/report_content_state.dart';
import 'package:twake_chat/domain/model/file_info/pending_file_info.dart';
import 'package:twake_chat/domain/drive/entities/drive_download_outcome.dart'
    show DriveDownloadedFile;
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart'
    show DriveException;
import 'package:twake_chat/pages/drive_picker/states/drive_pending_file.dart';
import 'package:twake_chat/pages/drive_picker/states/drive_picker_preparation.dart';
import 'package:twake_chat/pages/drive_picker/states/drive_pick_result.dart'
    show DrivePickFailure;
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/check_scheduled_messages_support_usecase.provider.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.provider.dart';
import 'package:twake_chat/domain/reactions/usecases/store_recent_reactions_usecase.provider.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/report_content_interactor.dart';
import 'package:twake_chat/domain/usecase/room/send_text_message_interactor.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';
import 'package:twake_chat/pages/gif_picker/gif_pending_file.dart';
import 'package:twake_chat/domain/gif/usecases/download_gif_usecase.provider.dart';
import 'package:twake_chat/pages/gif_picker/providers/gif_search_placeholder_provider.dart';
import 'package:twake_chat/pages/gif_picker/widgets/gif_picker_sheet.dart';
import 'package:twake_chat/pages/chat/chat_context_menu_actions.dart';
import 'package:twake_chat/pages/chat/chat_horizontal_action_menu.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/chat_scroll_bottom_pin.dart';
import 'package:twake_chat/pages/chat/chat_timeline_jump_mixin.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_candidate.dart';
import 'package:twake_chat/pages/chat/chat_view.dart';
import 'package:twake_chat/pages/chat/history_preload.dart';
import 'package:twake_chat/pages/chat/context_item_chat_action.dart';
import 'package:twake_chat/pages/chat/dialog_reject_invite_widget.dart';
import 'package:twake_chat/pages/chat/events/message_content_mixin.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat/jump_cache_extent.dart';
import 'package:twake_chat/pages/chat/providers/chat_providers.dart';
import 'package:twake_chat/data/unread_mention/models/timeline_mention_entry_mapper.provider.dart';
import 'package:twake_chat/domain/unread_mention/policy/unread_mention_policy.provider.dart';
import 'package:twake_chat/pages/chat/unread_mention_event_ids_cache.dart';
import 'package:twake_chat/pages/chat/providers/message_link_providers.dart';
import 'package:twake_chat/pages/report/material_report_flow_dialogs.dart';
import 'package:twake_chat/pages/poll/new_poll_flow.dart';
import 'package:twake_chat/pages/report/report_flow.dart';
import 'package:twake_chat/pages/scribe/scribe_controller.dart';
import 'package:twake_chat/presentation/enum/chat/right_column_type_enum.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/presentation/enum/chat/send_media_with_caption_status_enum.dart';
import 'package:twake_chat/presentation/extensions/chat/copy_message_link_extension.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';
import 'package:twake_chat/presentation/extensions/event_update_extension.dart';
import 'package:twake_chat/presentation/extensions/send_file_extension.dart';
import 'package:twake_chat/presentation/extensions/send_file_fake_event_extension.dart';
import 'package:twake_chat/presentation/extensions/send_file_web_extension.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/presentation/mixins/auto_mark_as_read_mixin.dart';
import 'package:twake_chat/presentation/mixins/common_media_picker_mixin.dart';
import 'package:twake_chat/presentation/mixins/delete_event_mixin.dart';
import 'package:twake_chat/presentation/mixins/move_to_thread_mixin.dart';
import 'package:twake_chat/presentation/mixins/go_to_direct_chat_mixin.dart';
import 'package:twake_chat/presentation/mixins/handle_clipboard_action_mixin.dart';
import 'package:twake_chat/presentation/mixins/leave_chat_mixin.dart';
import 'package:twake_chat/presentation/mixins/media_picker_mixin.dart';
import 'package:twake_chat/presentation/mixins/paste_image_mixin.dart';
import 'package:twake_chat/presentation/mixins/retry_text_message_mixin.dart';
import 'package:twake_chat/presentation/mixins/save_file_to_twake_downloads_folder_mixin.dart';
import 'package:twake_chat/presentation/mixins/save_media_to_gallery_android_mixin.dart';
import 'package:twake_chat/presentation/mixins/drive_import_mixin.dart';
import 'package:twake_chat/presentation/mixins/send_files_mixin.dart';
import 'package:twake_chat/presentation/mixins/send_files_with_caption_web_mixin.dart';
import 'package:twake_chat/presentation/mixins/unblock_user_mixin.dart';
import 'package:twake_chat/presentation/model/chat/view_event_list_ui_state.dart';
import 'package:twake_chat/presentation/model/forward/forward_argument.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/providers/upload_manager_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/extension/basic_event_extension.dart';
import 'package:twake_chat/utils/extension/event_status_custom_extension.dart';
import 'package:twake_chat/utils/extension/global_key_extension.dart';
import 'package:twake_chat/utils/extension/value_notifier_extension.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/join_invitation_error_extension.dart';
import 'package:twake_chat/utils/logging/sentry_tracked_events.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_list_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_member_count_reconciliation_extension.dart';
import 'package:twake_chat/utils/clipboard.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/album_timeline_index.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/recent_reactions_extension.dart';
import 'package:twake_chat/utils/room_draft_storage.dart';
import 'package:twake_chat/utils/toggle_reaction.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action_item_widget.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/mixins/drag_drog_file_mixin.dart';
import 'package:twake_chat/widgets/mixins/popup_context_menu_action_mixin.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_mixin.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_style.dart';
import 'package:twake_chat/widgets/mixins/twake_context_menu_mixin.dart';
import 'package:twake_chat/widgets/mixins/twake_context_menu_style.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart' as emoji_mart;
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/pages/chat/older_chat_link/older_chat_link_policy.dart';
import 'package:twake_chat/providers/emoji_data_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/images_picker/asset_counter.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart'
    hide ImagePicker;
import 'package:linagora_design_flutter/reaction/reaction_picker.dart';
import 'package:matrix/matrix.dart' hide Contact;
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:super_clipboard/super_clipboard.dart' show ClipboardReader;
import 'package:twake_chat/domain/voice_message/entities/shown_message.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/voice_message_extension.dart';

import 'events/audio_message/audio_player_widget.dart';
import 'events/audio_message/voice_autoplay_controller.dart';

part 'chat_scroll_to_event_mixin.dart';

typedef OnJumpToMessage = void Function(String eventId);

class Chat extends ConsumerStatefulWidget {
  final String roomId;
  final List<MatrixFile?>? shareFiles;
  final String? roomName;
  final void Function(RightColumnType)? onChangeRightColumnType;
  final Stream<String>? jumpToEventStream;

  /// Set on the thread screen: the chat then shows this thread only.
  final String? threadRootId;

  /// Thread opened to write its first reply.
  final bool startThread;

  const Chat({
    super.key,
    required this.roomId,
    this.shareFiles,
    this.roomName,
    this.onChangeRightColumnType,
    this.jumpToEventStream,
    this.threadRootId,
    this.startThread = false,
  });

  @override
  ChatController createState() => ChatController();
}

class ChatController extends ConsumerState<Chat>
    with
        CommonMediaPickerMixin,
        MediaPickerMixin,
        SendFilesWithCaptionWebMixin,
        SendFilesMixin,
        DriveImportMixin,
        PopupContextMenuActionMixin,
        PopupMenuWidgetMixin,
        DragDrogFileMixin,
        GoToDraftChatMixin,
        PasteImageMixin,
        HandleClipboardActionMixin,
        TwakeContextMenuMixin,
        MessageContentMixin,
        SaveFileToTwakeAndroidDownloadsFolderMixin,
        SaveMediaToGalleryAndroidMixin,
        LeaveChatMixin,
        DeleteEventMixin,
        MoveToThreadMixin<Chat>,
        UnblockUserMixin,
        RetryTextMessageMixin,
        AudioMixin,
        AutoMarkAsReadMixin,
        ChatTimelineJumpMixin,
        AssistantCommandsMixin<Chat> {
  emoji_mart.EmojiData get emojiData =>
      ref.read(emojiDataProvider).requireValue;

  /// Flag to prevent auto-loading history/future during programmatic scrolling
  bool _isProgrammaticScrolling = false;

  /// See [ChatScrollToEventMixin] in `chat_scroll_to_event_mixin.dart`.
  int _scrollGeneration = 0;
  int _programmaticScrollDepth = 0;

  /// When non-null, [ChatScrollView] uses this as `cacheExtent` so jump
  /// targets outside the normal cache can mount `AutoScrollTag`s.
  final jumpCacheExtent = JumpCacheExtent();

  double? get jumpListCacheExtent => jumpCacheExtent.value;

  /// Allows [ChatScrollToEventMixin] (extension in the same library) to
  /// rebuild; extensions cannot call protected [State.setState].
  void rebuildChatForJump() {
    if (mounted) setState(() {});
  }

  /// Completer to wait for timeline updates after requesting history
  Completer<void>? _timelineUpdateCompleter;

  static const double _isPortionAvailableToScroll = 64;

  static const Duration _delayHideStickyTimestampHeader = Duration(seconds: 2);

  static const int _defaultEventCountDisplay = 30;

  static const int _maxUnreadHistoryRequests = 3;

  static const double defaultMaxWidthReactionPicker = 326;

  static const double defaultMaxHeightReactionPicker = 360;

  final GlobalKey stickyTimestampKey = GlobalKey(
    debugLabel: 'stickyTimestampKey',
  );

  final responsive = getIt.get<ResponsiveUtils>();

  final getPinnedMessageInteractor = getIt.get<ChatGetPinnedEventsInteractor>();

  final pinnedEventsController = getIt.get<PinnedEventsController>();

  late final GetRecentReactionsUseCase _getRecentReactions;

  final ValueKey<String> chatComposerTypeAheadKey =
      ChatKeys.composerTypeAhead.valueKey;

  final ValueKey<String> _chatMediaPickerTypeAheadKey =
      ChatKeys.mediaPickerTypeAhead.valueKey;

  StreamSubscription? onUpdateEventStreamSubcription;

  StreamSubscription? ignoredUsersStreamSub;

  StreamSubscription<SyncUpdate>? _unreadMentionSyncSubscription;

  @override
  Room? room;

  Client? sendingClient;

  @override
  Timeline? timeline;

  MatrixState? matrix;

  Timer? _timestampTimer;

  String _markerReadLocation = '';

  String? unreadReceivedMessageLocation;

  /// Hides the first frame of the list, drawn at the bottom before the jump.
  bool isOpeningOnUnread = false;

  List<MatrixFile?>? get shareFiles => widget.shareFiles;

  String? get roomName => widget.roomName;

  @override
  String? get roomId => widget.roomId;

  @override
  DateTime? get roomCreationDate =>
      switch (room?.getState(EventTypes.RoomCreate)) {
        final MatrixEvent createEvent => createEvent.originServerTs,
        _ => null,
      };

  @override
  List<TimelineJumpCandidate> get timelineJumpCandidates => [
    for (final event in timeline?.events ?? const <Event>[])
      TimelineJumpCandidate(
        eventId: event.eventId,
        originServerTs: event.originServerTs,
        isVisible: event.isVisibleInGui,
      ),
  ];

  @override
  Future<bool> revealTimelineJumpEvent(String eventId) =>
      scrollToEventId(eventId, highlight: true);

  User? get user =>
      room?.unsafeGetUserFromMemoryOrFallback(room?.directChatMatrixID ?? '');

  final composerDebouncer = Debouncer<String>(
    const Duration(milliseconds: 100),
    initialValue: '',
  );

  bool get hasNoMessageEvents {
    if (timeline == null) return true;
    if (isThread) return false;

    final visibleEvents = timeline!.events.where(
      (event) => event.isVisibleInGui,
    );
    final validEvents = visibleEvents.where((event) {
      if (EventTypeRules.userContentTypes.contains(event.type)) {
        return true;
      }
      final currentMembership = event.content.tryGet<String>('membership');
      final prevMembership = event.prevContent?.tryGet<String>('membership');
      return event.type == EventTypes.RoomMember &&
          currentMembership == 'join' &&
          prevMembership == 'invite';
    });
    return validEvents.isEmpty;
  }

  bool get isSupportChat {
    return roomId == Matrix.of(context).supportChatRoomId;
  }

  bool get isEmptySupportChat {
    if (isThread) return false;
    final supportChatRoomId = Matrix.of(context).supportChatRoomId;
    if (supportChatRoomId == null) return false;

    if (timeline == null) return true;

    final visibleEvents = timeline!.events.where(
      (event) => event.isVisibleInGui,
    );
    final validEvents = visibleEvents.where(
      (event) => EventTypeRules.userContentTypes.contains(event.type),
    );
    return validEvents.isEmpty && isSupportChat;
  }

  final AutoScrollController scrollController = AutoScrollController();

  bool get _isAtBottom =>
      scrollController.hasClients &&
      scrollController.position.maxScrollExtent -
              scrollController.position.pixels <=
          2.0;

  late final ChatScrollBottomPin _bottomPin = ChatScrollBottomPin(
    scrollController: scrollController,
    onPinStart: _beginProgrammaticScroll,
    onPinEnd: _endProgrammaticScroll,
  );

  final KeyboardVisibilityController keyboardVisibilityController =
      KeyboardVisibilityController();

  final ValueNotifier<String?> focusHover = ValueNotifier(null);

  final ValueNotifier<String?> highlightedEventIdNotifier = ValueNotifier(null);

  final ValueNotifier<bool> openingPopupMenu = ValueNotifier(false);

  final ValueNotifier<bool> showScrollDownButtonNotifier = ValueNotifier(false);

  final UnreadMentionEventIdsCache _unreadMentionEventIdsCache =
      UnreadMentionEventIdsCache();

  int _timelineRevision = 0;

  final ValueNotifier<bool> showEmojiPickerNotifier = ValueNotifier(false);

  final ValueNotifier<bool> showEmojiPickerComposerNotifier = ValueNotifier(
    false,
  );

  final ValueNotifier<DateTime?> stickyTimestampNotifier = ValueNotifier(null);

  final ValueNotifier<bool> showFullEmojiPickerOnWebNotifier = ValueNotifier(
    false,
  );

  final ValueNotifier<ViewEventListUIState> openingChatViewStateNotifier =
      ValueNotifier(ViewEventListInitial());

  static const Duration _loadTimelineTimeLimit = Duration(seconds: 30);

  Timer? _loadTimelineTimer;

  final ValueNotifier<bool> isBlockedUserNotifier = ValueNotifier(false);

  final FocusSuggestionController _focusSuggestionController =
      FocusSuggestionController();

  final AutoScrollController pinnedMessageScrollController =
      AutoScrollController();

  final TextEditingController _captionsController = TextEditingController();

  final RoomDraftStorage _draftStorage = const RoomDraftStorage();

  Future<void> _clearDraft() =>
      _draftStorage.remove(roomId!, threadRootId: threadRootId);

  FocusNode inputFocus = FocusNode();

  FocusNode keyboardFocus = FocusNode();

  @override
  FocusNode chatFocusNode = FocusNode();

  final FocusNode rawKeyboardListenerFocusNode = FocusNode();

  final FocusNode searchEmojiFocusNode = FocusNode();

  Timer? typingCoolDown;
  Timer? typingTimeout;
  bool currentlyTyping = false;

  StreamSubscription<EventId>? _jumpToEventIdSubscription;

  StreamSubscription<String>? _jumpToEventFromSearchSubscription;

  // Track the last event ID we scrolled to from URL to prevent repeated scrolls
  String? _lastHighlightedEventId;

  /// URL `?event=` currently waiting on timeline (dedupes wait loops).
  String? _pendingUrlJumpEventId;

  bool get canSaveSelectedEvent =>
      selectedEvents.length == 1 &&
      {
        MessageTypes.Video,
        MessageTypes.Image,
        MessageTypes.Sticker,
        MessageTypes.Audio,
        MessageTypes.File,
      }.contains(selectedEvents.single.messageType);

  final showAddContactBanner = ValueNotifier(true);

  User? contactToAdd(List<UnifiedContact> contacts) {
    final isDirectChat = room?.isDirectChat == true;
    if (!isDirectChat) return null;

    final addressBookMatrixIds = contacts
        .where((contact) => contact.isAddressBookContact)
        .map((contact) => contact.matrixId)
        .toSet();
    return room?.getParticipants().firstWhereOrNull(
      (user) =>
          user.id != client.userID && !addressBookMatrixIds.contains(user.id),
    );
  }

  List<Event> selectedEvents = [];

  final Set<String> unfolded = {};

  final replyEventNotifier = ValueNotifier<Event?>(null);

  final editEventNotifier = ValueNotifier<Event?>(null);

  bool get selectMode => selectedEvents.isNotEmpty;

  Client get client => matrix?.client ?? Matrix.read(context).client;

  final int _loadHistoryCount = 100;

  final inputText = ValueNotifier('');

  String pendingText = '';

  DateTime _currentDateTimeEvent = DateTime.now();

  ChatScrollState _currentChatScrollState = ChatScrollState.endScroll;

  AutoScrollController suggestionScrollController = AutoScrollController();

  SuggestionsController<Map<String, String?>> suggestionsController =
      SuggestionsController();

  Future<void> _requestParticipants() async {
    if (room == null) return;
    try {
      await room!.requestParticipantsWithSummaryReconciliation(
        Membership.values
            .whereNot((membership) => membership == Membership.leave)
            .toList(),
        false,
        true,
      );
    } catch (e) {
      Logs().e(
        'Chat::_requestParticipants(): Failed to request participants',
        e,
      );
    }
  }

  bool isUnpinEvent(Event event) =>
      room?.pinnedEventIds.firstWhereOrNull(
        (eventId) => eventId == event.eventId,
      ) !=
      null;

  void updateInputTextNotifier() {
    if (audioRecordStateNotifier.value == AudioRecordState.recording ||
        audioRecordStateNotifier.value == AudioRecordState.paused) {
      return;
    }
    inputText.value = sendController.text;
  }

  bool isSelected(Event event) =>
      selectedEvents.any((e) => e.eventId == event.eventId);

  List<String> get unreadMentionEventIds {
    final room = this.room;
    final timeline = this.timeline;
    if (isThread || room == null || timeline == null) return const [];
    final events = timeline.events;
    return _unreadMentionEventIdsCache.eventIdsFor(
      (
        eventCount: events.length,
        newestEventId: events.firstOrNull?.eventId,
        readMarkerEventId: room.fullyRead,
        highlightCount: room.highlightCount,
        timelineRevision: _timelineRevision,
        pushRules: client.accountData[EventTypes.PushRules],
      ),
      () =>
          _findUnreadMentionEventIds(events, readMarkerEventId: room.fullyRead),
    );
  }

  List<String> _findUnreadMentionEventIds(
    List<Event> events, {
    required String readMarkerEventId,
  }) {
    final policy = ref.read(unreadMentionPolicyProvider);
    final mapper = ref.read(timelineMentionEntryMapperProvider);
    final unreadCount = policy.unreadCount(
      events.map((event) => event.eventId).toList(),
      readMarkerEventId: readMarkerEventId,
    );
    return policy.unreadMentionIds(
      mapper.toEntries(events.take(unreadCount), client: client),
    );
  }

  Future<bool> jumpToUnreadMention(String eventId) =>
      landOnEventId(eventId, allowContextualReload: false);

  String? _findUnreadReceivedMessageLocation() {
    final timeline = this.timeline;
    if (timeline == null) return null;
    final eventId = firstUnreadReceivedEventId(
      timeline.events,
      fullyRead: _markerReadLocation,
      userId: client.userID,
    );
    if (eventId != null) {
      Logs().d("Chat::getFirstUnreadEvent(): First unread event $eventId");
    }
    return eventId;
  }

  @override
  String? get threadRootId => widget.threadRootId;

  bool get isThread => threadRootId != null;

  ProviderSubscription<ThreadTimelineState>? _threadTimelineSubscription;

  ThreadTimelineState? get _threadView => _threadTimelineSubscription?.read();

  ThreadRef get _threadRef => ThreadRef(widget.roomId, threadRootId!);

  final Completer<void> _threadReady = Completer<void>();

  final Completer<void> _threadOpened = Completer<void>();

  late final ThreadReadMarker _threadReadMarker = ThreadReadMarker(
    (reply) =>
        room!.setThreadReadMarker(reply, ThreadRef(room!.id, threadRootId!)),
  );

  /// Events of the list: the room timeline, or the root and the replies of
  /// the thread (loaded by pages, completed by the live timeline), newest
  /// first.
  List<Event> get eventsToDisplay => isThread
      ? _threadView?.events ?? const <Event>[]
      : timeline?.events ?? const <Event>[];

  Map<String, List<Event>> _threadEventsByRoot = const {};

  /// Roots with at least one live reply: a thread just started here has no
  /// server summary yet, so the album index needs them.
  Set<String> get liveThreadRootIds => _threadEventsByRoot.keys.toSet();

  ThreadUnreadAccess? _threadUnreadStore;

  /// The thread counters of the account; widgets listen to it themselves.
  ThreadUnreadAccess? get threadUnreadStore => _threadUnreadStore;

  int threadUnreadCount(String rootId) =>
      threadUnreadStore?.unreadCount(ThreadRef(roomId!, rootId)) ?? 0;

  /// Groups the thread replies (and their edits) of the live timeline by root,
  /// so each card does not scan the whole timeline.
  void refreshThreadGrouping() {
    if (isThread || !AppConfig.threadsEnabled) return;
    final replies = <String, List<Event>>{};
    final rootOfReply = <String, String>{};
    final events = timeline?.events ?? const <Event>[];
    for (final event in events) {
      final root = event.threadRootId;
      if (root == null) continue;
      (replies[root] ??= []).add(event);
      rootOfReply[event.eventId] = root;
    }
    for (final event in events) {
      final root = rootOfReply[event.relationshipEventId];
      if (event.relationshipType == RelationshipTypes.edit && root != null) {
        replies[root]!.add(event);
      }
    }
    _threadEventsByRoot = replies;
  }

  ThreadSummary? threadSummaryOf(Event root) => isThread
      ? null
      : ThreadSummary.fromRoot(
          root,
          liveEvents: _threadEventsByRoot[root.eventId] ?? const [],
        );

  /// Text of the root, shown under the title of the thread screen.
  String get threadRootText {
    final tl = timeline;
    final root = eventsToDisplay.firstWhereOrNull(
      (e) => e.eventId == threadRootId,
    );
    if (tl == null || root == null) return '';
    return root
        .getDisplayEvent(tl)
        .calcLocalizedBodyFallback(
          MatrixLocals(L10n.of(context)!),
          withSenderNamePrefix: false,
          hideReply: true,
        );
  }

  bool isEventVisible(Event event) => isThread
      ? EventVisibilityResolver.isVisibleInTimeline(event, inThread: true)
      : event.isVisibleInGui;

  bool get isRequestingHistory => isThread
      ? _threadView?.isLoading == true
      : timeline?.isRequestingHistory == true;

  bool get canRequestHistory => isThread
      ? _threadView?.canLoadMore == true
      : timeline?.canRequestHistory == true && !_hasLoadedDeletedHistory;

  bool get _hasLoadedDeletedHistory =>
      timeline?.events.lastOrNull?.isDeletedByUser ?? false;

  /// Last synced event of the thread (its root while it has no reply): the
  /// event the next reply follows.
  String get threadLastEventId =>
      eventsToDisplay.firstWhereOrNull((e) => e.status.isSynced)?.eventId ??
      threadRootId!;

  @override
  ThreadSendTarget? get threadSendTarget => isThread
      ? ThreadSendTarget(
          rootEventId: threadRootId!,
          lastEventId: threadLastEventId,
        )
      : null;

  Future<void> _loadThread() async {
    if (room == null) return;
    _threadTimelineSubscription?.close();
    final threadTimeline = threadTimelineControllerProvider(_threadRef);
    _threadTimelineSubscription = ref.listenManual(
      threadTimeline,
      _onThreadTimelineChanged,
      fireImmediately: true,
    );
    await _threadOpened.future;
    if (!mounted) return;
    final error = _threadView?.lastError;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toLocalizedString(context))));
    }
    if (widget.startThread) _requestInputFocus();
  }

  void _onThreadTimelineChanged(
    ThreadTimelineState? previous,
    ThreadTimelineState next,
  ) {
    if (next.isOpened && !_threadOpened.isCompleted) _threadOpened.complete();
    final timeline = this.timeline;
    if (timeline != null && !identical(previous?.relations, next.relations)) {
      next.relations.forEach(timeline.addAggregatedEvent);
    }
    updateView();
  }

  Future<void> _loadMoreThreadReplies() {
    if (_threadTimelineSubscription == null) return Future.value();
    return ref
        .read(threadTimelineControllerProvider(_threadRef).notifier)
        .loadMore();
  }

  /// A thread is read only while its screen shows its last reply.
  void _markThreadRead() {
    final reply = eventsToDisplay.firstWhereOrNull(
      (e) => e.status.isSynced && e.threadRootId == threadRootId,
    );
    if (reply == null) return;
    unawaited(
      _threadReadMarker
          .read(reply)
          .catchError((Object e) => Logs().w('Unable to read the thread', e)),
    );
  }

  bool get _isSessionActive => room?.client.isLogged() == true;

  /// False when the request failed; the user was told.
  Future<bool> requestHistory({int? historyCount, StateFilter? filter}) async {
    try {
      if (isThread) {
        await _loadMoreThreadReplies();
      } else if (canRequestHistory && _isSessionActive) {
        Logs().v('Chat::requestHistory(): Requesting history...');
        await timeline!.requestHistory(
          historyCount: historyCount ?? _loadHistoryCount,
          filter: filter,
        );
      }
      return true;
    } catch (e, s) {
      Logs().w('Chat::requestHistory(): failed', e, s);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
      }
      return false;
    }
  }

  /// Whether the user is physically at the bottom of the live timeline
  bool get _isAtLiveBottom => timeline?.allowNewEvent == true && _isAtBottom;

  bool _markingLatestRead = false;

  /// Marks on return what arrived while the window was closed or in the
  /// background.
  AppLifecycleListener? _lifecycleListener;

  ProviderSubscription<VoiceAutoplayState>? _voiceAutoplaySubscription;

  void _markLatestReadIfAtBottom() {
    // A closed (macOS) or background window shows nothing: no read receipt.
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (isOpeningOnUnread || !_isAtLiveBottom || !_isSessionActive) return;
    // Under a thread screen this timeline stays mounted but is not seen.
    if (mounted &&
        !isThread &&
        ThreadRules.isThreadRoute(GoRouterState.of(context).uri)) {
      return;
    }
    if (isThread) return _markThreadRead();
    if (room?.notificationCount == 0 &&
        room?.hasNewMessagesWithThreads != true) {
      return;
    }
    if (_markingLatestRead) return;
    _markingLatestRead = true;
    timeline?.setMainTimelineReadMarker().whenComplete(() {
      _markingLatestRead = false;
    });
  }

  void _updateScrollController() async {
    if (!mounted) {
      return;
    }
    if (!scrollController.hasClients) return;
    showScrollDownButtonNotifier.value = !_isAtLiveBottom;

    // Mark-as-read must still run during jump-to-event: opening an unread
    // room scrolls to `fullyRead` with `_isProgrammaticScrolling`, and the
    // user (or tests) may reach the live bottom before that jump finishes.
    _markLatestReadIfAtBottom();

    // Skip auto-loading if we're doing programmatic scrolling
    if (_isProgrammaticScrolling) {
      return;
    }

    if (scrollController.position.pixels ==
            scrollController.position.maxScrollExtent ||
        scrollController.position.pixels == _isPortionAvailableToScroll) {
      requestFuture();
    }

    _handleRequestHistory();
  }

  /// After a failed request only the edge itself asks again: the band before
  /// it is crossed by many scroll updates.
  bool _historyPreloadFailed = false;

  Future<void> _handleRequestHistory() async {
    final position = scrollController.position;
    final extentToEdge = position.pixels - position.minScrollExtent;
    if (_historyPreloadFailed && extentToEdge > 0) return;
    if (!shouldPreloadHistory(
      extentToHistoryEdge: extentToEdge,
      viewportDimension: position.viewportDimension,
    )) {
      return;
    }
    if (isRequestingHistory || !canRequestHistory) return;
    _historyPreloadFailed = !await requestHistory();
  }

  void _loadDraft() async {
    final draft = await _draftStorage.read(roomId!, threadRootId: threadRootId);
    if (draft != null && draft.isNotEmpty) {
      sendController.text = draft;
      inputText.value = draft;
    }
  }

  void _keyboardListener(bool isKeyboardVisible) {}

  void handleDragDone(DropDoneDetails details) async {
    final matrixFiles = await onDragDone(details);
    final pendingText = sendController.text;
    sendController.clear();
    sendFileOnWebAction(
      context,
      room: room,
      pendingText: pendingText,
      matrixFilesList: matrixFiles,
      inReplyTo: replyEventNotifier.value,
      thread: threadSendTarget,
      onSendFileCallback: (result) async {
        await handleSendMediaCallback(
          result: result.status,
          pendingText: pendingText,
        );
      },
    );
  }

  void _handleReceivedShareFiles() {
    if (shareFiles != null && room != null) {
      final filesIsNotNull = shareFiles!.whereNotNull();
      ref
          .read(uploadManagerProvider)
          .uploadFileMobile(
            room: room!,
            fileInfos: filesIsNotNull
                .map((file) => FileInfo.fromMatrixFile(file))
                .toList(),
          );
    }
  }

  void _initUnreadLocation(String fullyRead) {
    _markerReadLocation = fullyRead;
    unreadReceivedMessageLocation = _findUnreadReceivedMessageLocation();
    isOpeningOnUnread = true;
    _openOnUnread(unreadReceivedMessageLocation ?? fullyRead, raised: false);
  }

  void _openOnUnread(String eventId, {required bool raised}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!raised && !_isRowMounted(eventId)) {
        // Build the list up to the first unread row, hidden for one frame.
        jumpCacheExtent.startUnreadOpening();
        rebuildChatForJump();
        _openOnUnread(eventId, raised: true);
        return;
      }
      // Stay on the live timeline so returning to the bottom can still mark
      // the room read (`allowNewEvent` must remain true).
      isOpeningOnUnread = false;
      scrollToEventId(eventId, highlight: false, allowContextualReload: false);
      if (raised) {
        jumpCacheExtent.endUnreadOpening(
          jumpInFlight: _isProgrammaticScrolling,
        );
      }
      rebuildChatForJump();
    });
  }

  Future<void> _requestHistoryUntil(String eventId) async {
    for (var i = 0; i < _maxUnreadHistoryRequests; i++) {
      final timeline = this.timeline;
      if (!mounted || timeline == null || _isProgrammaticScrolling) return;
      if (timeline.events.any((event) => event.eventId == eventId)) return;
      if (!timeline.canRequestHistory) return;
      if (!await requestHistory()) return;
    }
  }

  int _loadTimelineAttempt = 0;

  bool _isCurrentLoad(int attempt) =>
      mounted && attempt == _loadTimelineAttempt;

  void _tryLoadTimeline({bool keepsCachedEvents = false}) async {
    final attempt = ++_loadTimelineAttempt;
    _updateOpeningChatViewStateNotifier(
      ViewEventListLoading(keepsCachedEvents: keepsCachedEvents),
    );
    loadTimelineFuture = _getTimeline(loadAttempt: attempt);
    try {
      await loadTimelineFuture;
      if (!_isCurrentLoad(attempt)) return;
      if (isThread) {
        await _loadThread();
        if (!_threadReady.isCompleted) _threadReady.complete();
        if (!_isCurrentLoad(attempt)) return;
        _updateOpeningChatViewStateNotifier(ViewEventListSuccess());
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _markLatestReadIfAtBottom();
        });
        return;
      }
      final fullyRead = room?.fullyRead;
      final opensOnUnread =
          fullyRead != null &&
          fullyRead.isNotEmpty &&
          room?.hasNewMessagesWithThreads == true;
      if (opensOnUnread) await _requestHistoryUntil(fullyRead);
      if (!_isCurrentLoad(attempt)) return;
      // URL `?event=` jumps are scheduled from didChangeDependencies /
      // didUpdateWidget via `_scheduleJumpToUrlEventIfNeeded` — do not
      // start a second jump here (overlapping cacheExtent / scroll).
      await _tryRequestHistory(loadAttempt: attempt);
      if (!_isCurrentLoad(attempt)) return;
      // Do not move a list the user has been reading under the banner.
      if (opensOnUnread && !_showedCachedEvents) {
        // Log only when lastEvent is absent — scrolling to fullyRead may push it out of view.
        final lastEventId = room?.lastEvent?.eventId;
        final lastEventInTimeline =
            lastEventId != null &&
            (timeline?.events.any((e) => e.eventId == lastEventId) ?? false);
        if (lastEventId != null && !lastEventInTimeline) {
          final fullyReadInTimeline =
              timeline?.events.any((e) => e.eventId == fullyRead) ?? false;
          Logs().d(
            '${SentryTrackedEvents.missingLastMessage.message}: '
            '_tryLoadTimeline() lastEvent absent, will scroll to fullyRead '
            '(fullyRead=$fullyRead, fullyReadInTimeline=$fullyReadInTimeline, '
            'lastEventId=$lastEventId, allowNewEvent=${timeline?.allowNewEvent})',
          );
        }
        _initUnreadLocation(fullyRead);
      }
      // Mark read on open: a room already at the live bottom fires no scroll
      // and no timeline update
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_isProgrammaticScrolling) return;
        _markLatestReadIfAtBottom();
      });
    } catch (e, s) {
      Logs().wtf('Failed to load timeline', e, s);
      if (!_threadReady.isCompleted) _threadReady.complete();
      if (attempt == _loadTimelineAttempt) _showLoadTimelineFailure();
    }
  }

  void retryLoadTimeline() {
    final state = openingChatViewStateNotifier.value;
    _tryLoadTimeline(
      keepsCachedEvents: state is ViewEventListFailure && state.hasCachedEvents,
    );
  }

  bool _showedCachedEvents = false;

  bool get showsEventList {
    if (timeline == null) return false;
    return switch (openingChatViewStateNotifier.value) {
      ViewEventListSuccess() => true,
      ViewEventListFailure(:final hasCachedEvents) => hasCachedEvents,
      ViewEventListLoading(:final keepsCachedEvents) => keepsCachedEvents,
      _ => false,
    };
  }

  void _showLoadTimelineFailure() {
    if (!mounted) return;
    final hasCachedEvents =
        timeline?.events.any((event) => event.isVisibleInGui) ?? false;
    if (hasCachedEvents) _showedCachedEvents = true;
    _updateOpeningChatViewStateNotifier(
      ViewEventListFailure(hasCachedEvents: hasCachedEvents),
    );
  }

  void updateView() {
    if (!mounted) return;
    refreshThreadGrouping();
    setState(() => _timelineRevision++);

    _markLatestReadIfAtBottom();

    // Complete any pending timeline update waiters
    final completer = _timelineUpdateCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void onBackPress() {
    context.pop();
  }

  Future<void>? _setReadMarkerFuture;
  Event? _pendingReadMarkerEvent;

  @override
  Future<void> setReadMarker({String? eventId}) async {
    if (!mounted || room == null || eventId == null) return;
    // A thread is read by `_markThreadRead` when its last reply is shown.
    if (isThread) return;

    // Store the latest request
    Event? event;
    try {
      event = await room!.getEventById(eventId);
    } catch (e) {
      Logs().w('Chat::setReadMarker(): getEventById failed', e);
      return;
    }
    if (event == null ||
        event.status == EventStatus.sending ||
        event.status == EventStatus.error) {
      return;
    }
    _pendingReadMarkerEvent = event;

    // If already processing, just coalesce; the worker will pick it up.
    if (_setReadMarkerFuture != null) return;

    try {
      _setReadMarkerFuture = _processReadMarker();
      await _setReadMarkerFuture;
    } finally {
      _setReadMarkerFuture = null;
    }
  }

  Future<void> _processReadMarker() async {
    while (true) {
      if (!mounted) return;
      final timeline = this.timeline;
      if (timeline == null || timeline.events.isEmpty) return;

      var currentEvent = _pendingReadMarkerEvent;
      _pendingReadMarkerEvent = null;

      if (_isAtLiveBottom) {
        currentEvent = null;
      }

      Logs().d('Set read marker...', currentEvent?.eventId);

      try {
        await timeline.setMainTimelineReadMarker(event: currentEvent);
      } catch (e, s) {
        Logs().e('Failed to set read marker', e, s);
        return;
      }

      if (!mounted) return;
      if (currentEvent == null ||
          currentEvent.eventId == timeline.room.lastEvent?.eventId) {
        Matrix.of(context).backgroundPush?.cancelNotification(roomId!);
      }

      // If no new request arrived while we awaited, we're done.
      if (_pendingReadMarkerEvent == null) return;
    }
  }

  final FocusSuggestionController focusSuggestionController =
      FocusSuggestionController();

  void setSendingClient(Client? c) {
    // first cancle typing with the old sending client
    if (currentlyTyping) {
      // no need to have the setting typing to false be blocking
      typingCoolDown?.cancel();
      typingCoolDown = null;
      if (_isSessionActive) room!.setTyping(false);
      currentlyTyping = false;
    }
    // then set the new sending client
    setState(() => sendingClient = c);
  }

  int _sendRequests = 0;
  final _acceptedSends = <(String, String?, String?)>{};

  static const _assistantLookupTimeout = Duration(seconds: 3);

  Future<List<BotCommand>> loadBotCommands({Duration? lookupTimeout}) async {
    final room = this.room;
    final userId = room?.client.userID;
    if (room == null || userId == null) return const [];
    return loadAssistantCommands(
      userId: userId,
      roomId: room.id,
      reservedNames: room.client.commands.keys.toSet(),
      lookupTimeout: lookupTimeout,
    );
  }

  Future<BotCommandMessage?> _botCommandMessageOf(
    String text, {
    required bool editing,
  }) async {
    final policy = ref.read(botCommandPolicyProvider);
    final name = policy.typedName(text);
    if (name == null || editing || room!.client.commands.containsKey(name)) {
      return null;
    }
    return policy.messageFor(
      text,
      await loadBotCommands(lookupTimeout: _assistantLookupTimeout),
      maxLength: AppConfig.maxMessageLength,
    );
  }

  bool _editStartedSince(Event? editEvent, String typedText) =>
      editEventNotifier.value != null &&
      editEventNotifier.value != editEvent &&
      pendingText == typedText;

  void _clearComposerOf(String typedText, Event? editEvent) {
    if (_editStartedSince(editEvent, typedText)) {
      pendingText = '';
      return;
    }
    if (sendController.text != typedText) return;
    final isFocused = inputFocus.enclosingScope?.focusedChild == inputFocus;
    sendController.value = TextEditingValue(
      text: pendingText,
      selection: const TextSelection.collapsed(offset: 0),
    );
    if (!isFocused) inputFocus.unfocus();
    inputText.value = pendingText;
    setState(() {
      editEventNotifier.value = null;
      pendingText = '';
    });
  }

  Future<void> send({Map<String, Object?> extraContent = const {}}) async {
    showEmojiPickerNotifier.value = false;

    if (sendController.text.trim().isEmpty) return;
    final SendTextMessageInteractor sendTextMessageInteractor = ref.read(
      sendTextMessageInteractorProvider,
    );
    final request = ++_sendRequests;
    final typedText = sendController.text;
    final inReplyTo = replyEventNotifier.value;
    final editEvent = editEventNotifier.value;
    final currentTimeline = timeline;
    final editVersion = currentTimeline == null
        ? null
        : editEvent?.latestVersion(currentTimeline);
    final policy = ref.read(botCommandPolicyProvider);
    final botCommand = await _botCommandMessageOf(
      typedText.trim(),
      editing: editEvent != null,
    );
    if (!mounted ||
        request != _sendRequests ||
        (sendController.text != typedText &&
            !_editStartedSince(editEvent, typedText))) {
      return;
    }
    final accepted = (typedText, editEvent?.eventId, inReplyTo?.eventId);
    if (!_acceptedSends.add(accepted)) return;
    _storeInputTimeoutTimer?.cancel();
    try {
      await _clearDraft();
    } finally {
      _acceptedSends.remove(accepted);
    }

    final commandName = policy.typedName(typedText.trim());
    if (botCommand == null &&
        commandName != null &&
        !room!.client.commands.keys.contains(commandName)) {
      final l10n = L10n.of(context)!;
      final dialogResult = await showOkCancelAlertDialog(
        context: context,
        useRootNavigator: false,
        title: l10n.commandInvalid,
        message: l10n.commandMissing('/$commandName'),
        okLabel: l10n.sendAsText,
        cancelLabel: l10n.cancel,
      );
      if (dialogResult == OkCancelResult.cancel) return;
    }

    unawaited(
      sendTextMessageInteractor.execute(
        room: room!,
        text: botCommand?.text ?? typedText.trim(),
        inReplyTo: inReplyTo,
        editEvent: editEvent,
        editVersion: editVersion,
        thread: threadSendTarget,
        extraContent: {...extraContent, ...?botCommand?.content},
      ),
    );
    if (!mounted) return;
    if (replyEventNotifier.value == inReplyTo) _updateReplyEvent();
    _clearComposerOf(typedText, editEvent);
    if (editEvent != null &&
        (timeline?.allowNewEvent ?? true) &&
        !_isAtBottom) {
      return;
    }
    // Scroll after reply widget collapses and setState rebuilds the layout,
    // so maxScrollExtent is already correct before we jump.
    WidgetsBinding.instance.addPostFrameCallback((_) => scrollDown());
  }

  Future<bool> _confirmUnknownCommand(String text) async {
    final name = ref.read(botCommandPolicyProvider).typedName(text.trim());
    if (name == null || room!.client.commands.containsKey(name)) return true;
    final l10n = L10n.of(context)!;
    final dialogResult = await showOkCancelAlertDialog(
      context: context,
      useRootNavigator: false,
      title: l10n.commandInvalid,
      message: l10n.commandMissing('/$name'),
      okLabel: l10n.sendAsText,
      cancelLabel: l10n.cancel,
    );
    return dialogResult != OkCancelResult.cancel;
  }

  Future<void> sendVoiceMessageWeb() async {
    if (isRecordingTooShort) return discardRecordWeb();
    final duration = Duration(seconds: recordDurationWebNotifier.value);
    final path = await stopRecordWeb();

    if (path == null) {
      TwakeSnackBar.show(context, L10n.of(context)!.audioMessageFailedToSend);
      return;
    }

    final matrixFile = await createMatrixAudioFileFromPath(
      path: path,
      duration: duration,
    );

    if (matrixFile == null) {
      TwakeSnackBar.show(context, L10n.of(context)!.audioMessageFailedToSend);
      return;
    }

    final fileInfo = FileInfo(matrixFile.name, bytes: matrixFile.bytes);

    final txid = client.generateUniqueTransactionId();

    room?.sendingFilePlaceholders[txid] = matrixFile;

    final extraContent = {
      'info': {...matrixFile.info, 'duration': duration.inMilliseconds},
      'org.matrix.msc3245.voice': {},
      'org.matrix.msc1767.audio': {
        'duration': duration.inMilliseconds,
        'waveform': convertWaveformWeb(),
      },
    };

    final fakeImageEvent = await room?.sendFakeFileInfoEvent(
      fileInfo,
      txid: txid,
      messageType: MessageTypes.Audio,
      inReplyTo: replyEventNotifier.value,
      thread: threadSendTarget,
      extraContent: extraContent,
    );

    if (fakeImageEvent == null) {
      TwakeSnackBar.show(context, L10n.of(context)!.audioMessageFailedToSend);
      Logs().e('Failed to create fake image event for voice message');
      return;
    }

    await room!
        .sendFileOnWebEvent(
          matrixFile,
          txid: txid,
          fakeImageEvent: fakeImageEvent,
          inReplyTo: replyEventNotifier.value,
          thread: threadSendTarget,
          extraContent: extraContent,
        )
        .catchError((e) {
          room?.sendingFilePlaceholders.remove(txid);
          TwakeSnackBar.show(
            context,
            L10n.of(context)!.audioMessageFailedToSend,
          );
          Logs().e('Failed to send voice message', e);
          return null;
        });
    _updateReplyEvent();
  }

  Future<void> sendVoiceMessageAction({
    required TwakeAudioFile audioFile,
    required String path,
    required Duration time,
    required List<int> waveform,
  }) async {
    final fileInfo = FileInfo(audioFile.name, filePath: path);

    final txid = client.generateUniqueTransactionId();

    room?.sendingFilePlaceholders[txid] = audioFile;

    final extraContent = {
      'info': {...audioFile.info, 'duration': time.inMilliseconds},
      'org.matrix.msc3245.voice': {},
      'org.matrix.msc1767.audio': {
        'duration': time.inMilliseconds,
        'waveform': waveform,
      },
    };

    final fakeImageEvent = await room?.sendFakeFileInfoEvent(
      fileInfo,
      txid: txid,
      messageType: MessageTypes.Audio,
      inReplyTo: replyEventNotifier.value,
      thread: threadSendTarget,
      extraContent: extraContent,
    );

    if (fakeImageEvent == null) {
      TwakeSnackBar.show(context, L10n.of(context)!.audioMessageFailedToSend);
      Logs().e('Failed to create fake event for voice message');
      return;
    }

    await room!
        .sendFileEventMobile(
          fileInfo,
          txid: txid,
          msgType: MessageTypes.Audio,
          fakeImageEvent: fakeImageEvent,
          inReplyTo: replyEventNotifier.value,
          thread: threadSendTarget,
          extraContent: extraContent,
        )
        .whenComplete(() {
          room?.sendingFilePlaceholders.remove(txid);
        })
        .catchError((e) {
          TwakeSnackBar.show(
            context,
            L10n.of(context)!.audioMessageFailedToSend,
          );
          Logs().e('Failed to send voice message', e);
          return null;
        });
    _updateReplyEvent();
  }

  void onEmojiAction(TapDownDetails tapDownDetails) {
    if (PlatformInfos.isMobile) return;

    showEmojiPickerComposerNotifier.value = true;
  }

  void copySelectedEventsAction() async {
    if (selectedEvents.length == 1) {
      await selectedEvents.first.copy(context, timeline!);
      return;
    }
    await selectedEvents.copyTexts(context, timeline!);
  }

  void copyEventsAction(Event event) async {
    await event.copy(context, timeline!);
    if (!mounted) return;

    showEmojiPickerNotifier.value = false;
    _clearSelectEvent();
  }

  Future<void> copyMessageLinkAction(Event event) async {
    final link = ref.read(
      messageLinkProvider(roomId: event.room.id, eventId: event.eventId),
    );
    await context.copyMessageLink(link);
  }

  bool _canCreateTaskFrom(Event event) =>
      event.canBecomeTask && ref.read(canCreateTasksProvider);

  Future<void> createTaskAction(Event event) => const CreateTaskFlow().run(
    context,
    draft: const TaskDraftPolicy().fromMessage(
      text: event.taskText(context, timeline!),
      author: event.senderFromMemoryOrFallback.calcDisplayname(),
      roomName: event.room.getLocalizedDisplayname(
        MatrixLocals(L10n.of(context)!),
      ),
      link: ref.read(
        messageLinkProvider(roomId: event.room.id, eventId: event.eventId),
      ),
    ),
  );

  /// Copies the caption of an album as text, never one of its images.
  void copyAlbumCaptionAction(Event caption) async {
    await caption.copyTextEvent(context, timeline!);
    if (!mounted) return;

    showEmojiPickerNotifier.value = false;
    _clearSelectEvent();
  }

  /// Reports [event], or every image of an album when [albumEvents] is set.
  void reportEventAction(Event event, {List<Event>? albumEvents}) async {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return;
    }
    final l10n = L10n.of(context)!;
    await ReportFlow(
      dialogs: MaterialReportFlowDialogs(context),
      l10n: l10n,
    ).run(
      title: l10n.report,
      description: l10n.reportDesc,
      isConfirmRequired: false,
      submit: (reason) => _reportEvents(albumEvents ?? [event], reason),
    );
  }

  Future<void> _reportEvents(List<Event> events, String reason) async {
    try {
      for (final reported in events) {
        final state = await getIt
            .get<ReportContentInteractor>()
            .execute(
              client: client,
              roomId: reported.roomId!,
              eventId: reported.eventId,
              reason: reason,
            )
            .last;
        state.fold((failure) {
          if (failure is ReportContentFailure) throw failure.exception;
        }, (_) {});
      }
    } finally {
      showEmojiPickerNotifier.value = false;
      _clearSelectEvent();
    }
  }

  void deleteSelectedEventsAction() => deleteEventsAction(
    context,
    selectedEvents.toList(),
    onConfirmed: clearSelectedEvents,
  );

  List<Client?> get clientsInRoom {
    final clients = matrix!.currentClients;
    clients.removeWhere((c) => c!.getRoomById(roomId!) == null);
    return clients;
  }

  bool get canDeleteSelectedEvents =>
      selectedEvents.canDeleteAll(isArchived: isArchived);

  bool get canEditSelectedEvents {
    if (isArchived ||
        selectedEvents.length != 1 ||
        !selectedEvents.first.status.isSent) {
      return false;
    }
    return clientsInRoom.any(
      (cl) => selectedEvents.first.senderId == cl!.userID,
    );
  }

  /// Forwards the selected events, else [albumEvents] (every image of an
  /// album), else [event].
  void forwardEventsAction({Event? event, List<Event>? albumEvents}) async {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return;
    }
    if (event != null && !event.status.isAvailable) {
      return;
    }
    final events = selectedEvents.isNotEmpty
        ? selectedEvents
        : albumEvents ?? [?event];
    final messages = const MediaBatchStamp().restampForwarded(
      events
          .map(
            (msg) => msg
                .getDisplayEventWithoutEditEvent(timeline!)
                .formatContentForwards(),
          )
          .toList(),
    );
    _clearSelectEvent();
    ForwardRoute($extra: ForwardArgument(messages: messages)).push(context);
  }

  void sendAgainAction() {
    final event = selectedEvents.first;
    if (event.status.isError) {
      event.sendAgain();
    }
    final allEditEvents = event
        .aggregatedEvents(timeline!, RelationshipTypes.edit)
        .where((e) => e.status.isError);
    for (final e in allEditEvents) {
      e.sendAgain();
    }
    _clearSelectEvent();
  }

  void editAction({Event? editEvent}) {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return;
    }
    if (replyEventNotifier.value != null) {
      cancelReplyEventAction();
    }
    final eventToEdit = editEvent ?? selectedEvents.first;

    if (!eventToEdit.status.isAvailable) {
      return;
    }
    pendingText = sendController.text;
    editEventNotifier.value = eventToEdit;
    sendController.text = eventToEdit.isCaptionModeOrReply()
        ? eventToEdit.plaintextBody
        : eventToEdit
              .getDisplayEventWithoutEditEvent(timeline!)
              .calcLocalizedBodyFallback(
                MatrixLocals(L10n.of(context)!),
                withSenderNamePrefix: false,
                hideReply: true,
              );

    _clearSelectEvent();
    _requestInputFocus();
  }

  void replyAction({Event? replyTo}) {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return;
    }
    if (editEventNotifier.value != null) {
      cancelEditEventAction();
    }
    if (replyTo?.status.isAvailable == false) {
      return;
    }
    _updateReplyEvent(event: replyTo ?? selectedEvents.first);
    _clearSelectEvent();
    _requestInputFocus();
  }

  Future<void>? loadTimelineFuture;

  void requestFuture() async {
    final timeline = this.timeline;
    if (timeline == null) return;
    if (!timeline.canRequestFuture ||
        timeline.isRequestingFuture ||
        !_isSessionActive) {
      return;
    }
    Logs().v('Chat::requestFuture(): Requesting future...');
    try {
      await timeline.requestFuture(historyCount: _loadHistoryCount);
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text((err).toLocalizedString(context))),
        );
      }
      rethrow;
    } finally {
      // The SDK clears isRequestingFuture after its last onUpdate, so nothing
      // else rebuilds the list to hide the top loader.
      if (mounted) setState(() {});
    }
  }

  Future<void> _getTimeline({
    String? eventContextId,
    int? commitOnlyIfJumpGeneration,
    int? loadAttempt,
  }) async {
    await Matrix.of(context).client.roomsLoading;
    await Matrix.of(context).client.accountDataLoading;
    if (eventContextId != null &&
        (!eventContextId.isValidMatrixId || eventContextId.sigil != '\$')) {
      eventContextId = null;
    }

    // Speculative jump loads must not cancel a newer jump's timeline before
    // the await; the caller already cleared `timeline` when appropriate.
    if (commitOnlyIfJumpGeneration == null && timeline != null) {
      timeline!.cancelSubscriptions();
    }

    Timeline? loaded;
    try {
      loaded = await room?.getTimeline(
        onUpdate: updateView,
        eventContextId: eventContextId,
      );
      // Closed while loading: nothing else would cancel this timeline.
      if (!mounted) {
        loaded?.cancelSubscriptions();
        return;
      }
    } catch (e, s) {
      Logs().w('Unable to load timeline on event ID $eventContextId', e, s);
      if (!mounted) {
        loaded?.cancelSubscriptions();
        return;
      }
      loaded = await room?.getTimeline(onUpdate: updateView);
      if (!mounted) {
        loaded?.cancelSubscriptions();
        return;
      }
    }

    if (!mounted) {
      loaded?.cancelSubscriptions();
      return;
    }

    if (commitOnlyIfJumpGeneration != null &&
        commitOnlyIfJumpGeneration != _scrollGeneration) {
      // A newer jump superseded this load — discard without touching the
      // shared timeline the current jump may already own.
      loaded?.cancelSubscriptions();
      return;
    }

    if (loadAttempt != null && loadAttempt != _loadTimelineAttempt) {
      loaded?.cancelSubscriptions();
      return;
    }

    if (timeline != null && !identical(timeline, loaded)) {
      timeline!.cancelSubscriptions();
    }
    timeline = loaded;
    refreshThreadGrouping();
    timeline?.requestKeys(onlineKeyBackupOnly: false);
    if (loaded != null) {
      unawaited(
        ref.read(uploadManagerProvider).failInterruptedUploads(loaded.events),
      );
    }
    if (!isThread && room!.markedUnread) room?.markUnread(false);

    // Debug: log if room's lastEvent is absent from the freshly loaded timeline
    final lastEvent = room?.lastEvent;
    final loadedEvents = timeline?.events;
    if (lastEvent != null && loadedEvents != null) {
      final found = loadedEvents.any((e) => e.eventId == lastEvent.eventId);
      if (!found) {
        Logs().d(
          '${SentryTrackedEvents.missingLastMessage.message}: '
          '_getTimeline() timeline does not contain room lastEvent '
          '(lastEventId=${lastEvent.eventId}, contextId=$eventContextId, '
          'timelineCount=${loadedEvents.length}, '
          'allowNewEvent=${timeline?.allowNewEvent})',
        );
      }
    }

    return;
  }

  void scrollDown() async {
    if (timeline == null) return;
    // A contextual jump owns the timeline window; reloading it here would
    // replace the jump's target window with the live one mid-jump.
    if (_isProgrammaticScrolling) return;
    if (!timeline!.allowNewEvent) {
      // Cancel subscriptions BEFORE nulling the reference to avoid
      // leaking the old Timeline's 5 stream subscriptions.
      timeline!.cancelSubscriptions();
      final jumpGeneration = _scrollGeneration;
      setState(() {
        timeline = null;
        loadTimelineFuture =
            _getTimeline(commitOnlyIfJumpGeneration: jumpGeneration).onError((
              e,
              s,
            ) {
              Logs().wtf('Chat::scrollDown(): Unable to load timeline', e, s);
            });
      });
      await loadTimelineFuture;
      // `_getTimeline()` assigns `timeline` directly (no setState) — the
      // Sliver only picks up the new timeline, and therefore the true
      // maxScrollExtent, on the next build. Without waiting here, the
      // jumpTo below can still target the previous (contextual-window)
      // scroll metrics, landing short of the real bottom by roughly the
      // height of the last row (e.g. an image+caption bubble).
      if (!mounted) return;
      setState(() {});
      await SchedulerBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _bottomPin.start();
    _handleHideStickyTimestamp();
  }

  void forgetRoom() async {
    final archived = room!;
    final keeper = ref.read(archivedRoomsKeeperProvider);
    final result = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => keeper.forgetAndDrop(archived),
    );
    if (result.error != null || !mounted) return;
    const ArchiveRoute().go(context);
  }

  void typeEmoji(String emoji) {
    if (emoji.isEmpty) return;
    final text = sendController.text;
    final selection = sendController.selection;
    final newText = sendController.text.isEmpty
        ? emoji
        : text.replaceRange(selection.start, selection.end, emoji);
    sendController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        // don't forget an UTF-8 combined emoji might have a length > 1
        offset: selection.baseOffset + emoji.length,
      ),
    );
    _requestInputFocus();
  }

  Future<emoji_mart.Category?> getRecentEmoji() =>
      _getRecentReactions.recentCategory();

  /// Completes once the recent reaction is persisted. A storage failure is
  /// logged by `executeOrLog` and never thrown, so a caller that awaits this
  /// can still go on with the action.
  Future<void> handleStoreRecentReactions(String emoji, {String? emojiId}) =>
      ref
          .read(storeRecentReactionsUseCaseProvider)
          .executeOrLog(emojiId: emojiId ?? _recentReactionId(emoji));

  String _recentReactionId(String emoji) => emojiData.getIdByEmoji(emoji);

  Future<bool> _sendEmojiAction({
    required String emoji,
    String? emojiId,
    required Event event,
  }) async {
    if (!mounted) return false;
    final sendingRoom = room!;
    // Not awaited, so a second pick already sees this reaction's local echo.
    unawaited(handleStoreRecentReactions(emoji, emojiId: emojiId));
    return await sendingRoom.sendReaction(event.eventId, emoji) != null;
  }

  /// [albumEvents] are every image of an album: the user's reactions are
  /// looked up on all of them, a new one goes to [event] (the first image).
  Future<void> toggleReactionAction({
    required String emoji,
    String? emojiId,
    required Event event,
    List<Event>? albumEvents,
    bool? react,
  }) async {
    final timeline = this.timeline;
    final myReactions = timeline == null
        ? <Event>[]
        : (albumEvents ?? [event]).myReactionsIn(timeline);
    final wanted = react ?? !hasSentReaction(emoji, myReactions);
    try {
      await toggleReaction(
        room: event.room,
        emoji: emoji,
        myReactions: myReactions,
        react: wanted,
        sendReaction: () =>
            _sendEmojiAction(emoji: emoji, emojiId: emojiId, event: event),
      );
    } catch (e, s) {
      Logs().e('Failed to toggle reaction $emoji', e, s);
      if (!mounted) return;
      TwakeSnackBar.showError(
        context,
        L10n.of(context)!.oopsSomethingWentWrong,
        onRetry: () => toggleReactionAction(
          emoji: emoji,
          emojiId: emojiId,
          event: event,
          albumEvents: albumEvents,
          react: wanted,
        ),
      );
    }
  }

  void clearSelectedEvents() {
    showEmojiPickerNotifier.value = false;

    _clearSelectEvent();
  }

  void clearSingleSelectedEvent() {
    if (selectedEvents.length <= 1) {
      clearSelectedEvents();
    }
  }

  void editSelectedEventAction() {
    final client = clientsInRoom.firstWhere(
      (cl) => selectedEvents.first.senderId == cl!.userID,
      orElse: () => null,
    );
    if (client == null) {
      return;
    }
    setSendingClient(client);
    setState(() {
      pendingText = sendController.text;
      editEventNotifier.value = selectedEvents.first;
    });
    inputText.value = sendController.text = editEventNotifier.value!
        .getDisplayEventWithoutEditEvent(timeline!)
        .calcLocalizedBodyFallback(
          MatrixLocals(L10n.of(context)!),
          withSenderNamePrefix: false,
          hideReply: true,
        );
    _clearSelectEvent();

    _requestInputFocus();
  }

  void goToNewRoomAction() async {
    if (OkCancelResult.ok !=
        await showOkCancelAlertDialog(
          useRootNavigator: false,
          context: context,
          title: L10n.of(context)!.goToTheNewRoom,
          message: room!
              .getState(EventTypes.RoomTombstone)!
              .parsedTombstoneContent
              .body,
          okLabel: L10n.of(context)!.ok,
          cancelLabel: L10n.of(context)!.cancel,
        )) {
      return;
    }
    final result = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => room!.client.joinRoom(
        room!
            .getState(EventTypes.RoomTombstone)!
            .parsedTombstoneContent
            .replacementRoom,
      ),
    );
    await TwakeDialog.showFutureLoadingDialogFullScreen(future: room!.leave);
    final newRoomId = result.result;
    if (result.error == null && newRoomId != null) {
      RoomRoute(roomid: newRoomId).go(context);
    }
  }

  String? get olderChatRoomId => const OlderChatLinkPolicy().olderRoomIdToShow(
    isThread: isThread,
    canRequestHistory: timeline?.canRequestHistory,
    createContent: room?.getState(EventTypes.RoomCreate)?.content,
    openingOf: _olderChatOpeningOf,
  );

  OlderChatOpening? _olderChatOpeningOf(String roomId) =>
      switch (room?.client.getRoomById(roomId)?.membership) {
        Membership.join || Membership.invite => OlderChatOpening.room,
        Membership.leave => OlderChatOpening.archive,
        Membership.ban || Membership.knock || null => null,
      };

  void openOlderChatAction(String roomId) {
    switch (_olderChatOpeningOf(roomId)) {
      case OlderChatOpening.room:
        RoomRoute(roomid: roomId).go(context);
      case OlderChatOpening.archive:
        ArchiveRoomRoute(roomid: roomId).go(context);
      case null:
        return;
    }
  }

  void onSelectMessage(Event event) {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return;
    }
    if (!event.redacted) {
      if (selectedEvents.contains(event)) {
        _removeSelectEvent(event);
      } else {
        _addSelectEvent([event]);
      }
      selectedEvents.sort(
        (a, b) => a.originServerTs.compareTo(b.originServerTs),
      );
    }
  }

  /// Adds [events] to the selection at once: one recording check and one
  /// rebuild, not one per event.
  void selectEvents(List<Event> events) {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return;
    }
    _addSelectEvent([
      for (final event in events)
        if (!event.redacted && !selectedEvents.contains(event)) event,
    ]);
    selectedEvents.sort((a, b) => a.originServerTs.compareTo(b.originServerTs));
  }

  int? findChildIndexCallback(Key key, Map<String, int> thisEventsKeyMap) {
    // this method is called very often. As such, it has to be optimized for speed.
    if (key is! ValueKey) {
      return null;
    }
    final eventId = key.value;
    if (eventId is! String) {
      return null;
    }
    // first fetch the last index the event was at
    final index = thisEventsKeyMap[eventId];
    if (index == null) {
      return null;
    }
    // we need to +1 as 0 is the typing thing at the bottom
    return index + 1;
  }

  void onInputBarSubmitted() => _submitInput();

  var _supportsScheduling = false;

  List<SendMenuAction> sendMenuActions() {
    if (!_supportsScheduling) unawaited(_checkSchedulingSupport());
    final replyEvent = replyEventNotifier.value;
    return SendMenuAction.offeredFor(
      isThreadReply:
          isThread ||
          (replyEvent != null && ThreadRules.threadRootOf(replyEvent) != null),
      isEditing: editEventNotifier.value != null,
      isCommand: room!.isKnownCommand(sendController.text.trim()),
      canSchedule: _supportsScheduling && _offersScheduling,
    );
  }

  bool get _offersScheduling =>
      PlatformInfos.isMobile &&
      !isThread &&
      !room!.encrypted &&
      _isActiveAccount(room!.client);

  bool _isActiveAccount(Client client) =>
      identical(ref.read(activeMatrixClientProvider), client);

  Future<void> _checkSchedulingSupport() async {
    if (!_offersScheduling) return;
    try {
      final supported = await ref
          .read(checkScheduledMessagesSupportUseCaseProvider)
          .execute();
      if (mounted) _supportsScheduling = supported;
    } on ScheduledMessageException {
      return;
    }
  }

  void onSendMenuAction(SendMenuAction action) {
    switch (action) {
      case SendMenuAction.sendWithoutSound:
        _submitInput(extraContent: const {silentContentKey: true});
      case SendMenuAction.scheduleMessage:
        unawaited(_scheduleInput());
    }
  }

  final schedulingNotifier = ValueNotifier(false);

  void openScheduledMessages() {
    final room = this.room;
    if (room == null || !_isActiveAccount(room.client)) return;
    ref.invalidate(roomScheduledMessagesProvider(room.id));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ScheduledMessagesView(
          roomId: room.id,
          isEncrypted: () => room.encrypted,
          isActiveAccount: () => _isActiveAccount(room.client),
        ),
      ),
    );
  }

  void _readScheduledMessagesOnArrival(Room room) {
    if (!_isActiveAccount(room.client)) return;
    final scheduled = roomScheduledMessagesProvider(room.id);
    if (!ref.exists(scheduled)) return;
    if (ref.read(scheduled) case AsyncData(value: [])) return;
    ref.read(scheduled.notifier).readAgain();
  }

  ScheduleMessageControllerProvider _scheduling(Room room) =>
      scheduleMessageControllerProvider(
        accountId: room.client.clientName,
        roomId: room.id,
      );

  void _listenScheduling(Room room) {
    final scheduling = _scheduling(room);
    final subscription = ref.listenManual(
      scheduling,
      (_, next) => _onSchedulingChanged(scheduling, next),
    );
    _onSchedulingChanged(scheduling, subscription.read());
  }

  void _onSchedulingChanged(
    ScheduleMessageControllerProvider scheduling,
    ScheduleMessageState state,
  ) {
    switch (state) {
      case ScheduleMessageScheduled(:final text):
        _clearScheduledInput(text);
        ref.invalidate(roomScheduledMessagesProvider(widget.roomId));
      case ScheduleMessageFailed(:final error):
        if (error is ScheduledMessagesUnsupported) _supportsScheduling = false;
        _showScheduleError(error);
        ref.read(scheduling.notifier).acknowledgeFailure();
      case ScheduleMessageIdle() || ScheduleMessageSending():
        break;
    }
    schedulingNotifier.value = state is ScheduleMessageSending;
  }

  var _isPickingScheduleTime = false;

  Future<void> _scheduleInput() async {
    final room = this.room;
    final text = sendController.text.trim();
    if (room == null || text.isEmpty) return;
    if (schedulingNotifier.value ||
        _isPickingScheduleTime ||
        _acceptedSends.isNotEmpty) {
      return;
    }
    try {
      ref.read(scheduledTextPolicyProvider).check(text);
    } on ScheduledMessageException catch (error) {
      _showScheduleError(error);
      return;
    }
    final replyEvent = replyEventNotifier.value;
    final sendAt = await _pickScheduleTime();
    if (sendAt == null ||
        !mounted ||
        schedulingNotifier.value ||
        _acceptedSends.isNotEmpty) {
      return;
    }
    if (!_isActiveAccount(room.client)) return;
    if (sendController.text.trim() != text ||
        replyEventNotifier.value != replyEvent ||
        editEventNotifier.value != null) {
      return;
    }
    final scheduled = await ref
        .read(_scheduling(room).notifier)
        .schedule(
          text: text,
          sendAt: sendAt,
          replyToEventId: replyEvent?.eventId,
        );
    if (!scheduled) return;
    await _removeScheduledDraft(room.id, text);
    if (!mounted) return;
    if (replyEventNotifier.value == replyEvent) _updateReplyEvent();
    TwakeSnackBar.show(context, L10n.of(context)!.messageScheduled);
  }

  Future<DateTime?> _pickScheduleTime() async {
    _isPickingScheduleTime = true;
    try {
      if (!await _confirmUnknownCommand(sendController.text)) return null;
      if (!mounted) return null;
      return await const ScheduleMessagePicker().pick(context);
    } finally {
      _isPickingScheduleTime = false;
    }
  }

  void _clearScheduledInput(String text) {
    if (editEventNotifier.value != null) {
      _cancelDraftWriteOf(text);
      if (pendingText.trim() == text) setState(() => pendingText = '');
    } else if (sendController.text.trim() == text) {
      _storeInputTimeoutTimer?.cancel();
      sendController.clear();
      inputText.value = '';
    }
  }

  void _cancelDraftWriteOf(String text) {
    if (_pendingDraftText?.trim() == text) _storeInputTimeoutTimer?.cancel();
  }

  Future<void> _removeScheduledDraft(String roomId, String text) async {
    _cancelDraftWriteOf(text);
    try {
      await _draftStorage.removeIf(roomId, (draft) => draft.trim() == text);
    } on Exception catch (e, s) {
      Logs().w('Chat::_removeScheduledDraft(): failed', e, s);
    }
  }

  void _showScheduleError(ScheduledMessageException error) {
    if (!mounted) return;
    TwakeSnackBar.showError(
      context,
      const ScheduledMessageErrorText().of(L10n.of(context)!, error),
    );
  }

  void _submitInput({Map<String, Object?> extraContent = const {}}) async {
    if (schedulingNotifier.value) return;
    final roomId = room?.id;
    if (roomId != null && ref.read(scribeControllerProvider(roomId))) return;
    await Future.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    FocusScope.of(context).requestFocus(inputFocus);
    await send(extraContent: extraContent);
  }

  void unpinEvent(String eventId) async {
    final response = await showOkCancelAlertDialog(
      context: context,
      title: L10n.of(context)!.unpin,
      message: L10n.of(context)!.confirmEventUnpin,
      okLabel: L10n.of(context)!.unpin,
      cancelLabel: L10n.of(context)!.cancel,
    );
    if (response == OkCancelResult.ok) {
      final events = room!.pinnedEventIds
        ..removeWhere((oldEvent) => oldEvent == eventId);
      TwakeDialog.showFutureLoadingDialogFullScreen(
        future: () => room!.setPinnedEvents(events),
      );
    }
  }

  void pinEventAction(Event event) async {
    final room = this.room;
    if (room == null) return;
    final pinnedEventIds = room.pinnedEventIds;
    final selectedEventIds = event.eventId;
    final unpin = isUnpinEvent(event);
    if (unpin) {
      pinnedEventIds.removeWhere(selectedEventIds.contains);
    } else {
      pinnedEventIds.add(selectedEventIds);
    }
    await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => room.setPinnedEvents(pinnedEventIds),
    );
    _getPinnedEvents(
      isUnpin: unpin,
      roomId: room.id,
      client: room.client,
      eventId: selectedEventIds,
    );
  }

  Timer? _storeInputTimeoutTimer;
  String? _pendingDraftText;
  static const Duration _storeInputTimeout = Duration(milliseconds: 500);

  void _storeDraft(String text) {
    _storeInputTimeoutTimer?.cancel();
    _pendingDraftText = text;
    _storeInputTimeoutTimer = Timer(_storeInputTimeout, () async {
      _pendingDraftText = null;
      await _draftStorage.save(roomId!, text, threadRootId: threadRootId);
    });
  }

  void replaceDraft(String text) {
    sendController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _storeDraft(text);
  }

  void onInputBarChanged(String text) {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      return;
    }
    _storeDraft(text);
    typingCoolDown?.cancel();
    typingCoolDown = Timer(const Duration(seconds: 2), () {
      typingCoolDown = null;
      currentlyTyping = false;
      if (_isSessionActive) room!.setTyping(false);
    });
    typingTimeout ??= Timer(const Duration(seconds: 30), () {
      typingTimeout = null;
      currentlyTyping = false;
    });
    if (!currentlyTyping && _isSessionActive) {
      currentlyTyping = true;
      room!.setTyping(
        true,
        timeout: const Duration(seconds: 30).inMilliseconds,
      );
    }
    inputText.value = text;
  }

  bool get isArchived =>
      {Membership.leave, Membership.ban}.contains(room?.membership);

  bool get isPeerGone => room?.isAbandonedDMRoom == true;

  bool get canSendMessages =>
      room?.canPostMessages == true && room?.membership == Membership.join;

  bool canStartVideoCall(String? videoCallBaseUrl) =>
      canSendMessages && videoCallBaseUrl != null;

  void cancelReplyEventAction() => setState(() {
    _updateReplyEvent();
  });

  void cancelEditEventAction() => setState(() {
    if (editEventNotifier.value != null) {
      inputText.value = sendController.text = pendingText;
    }
    editEventNotifier.value = null;
  });

  void onSendFileClick(BuildContext context) async {
    if (PlatformInfos.isMobile) {
      _showMediaPicker(context);
    } else {
      final pendingText = sendController.text;
      final matrixFiles = await pickFilesFromSystem();
      if (matrixFiles.isEmpty) return;
      sendController.clear();

      sendFileOnWebAction(
        context,
        pendingText: pendingText,
        inReplyTo: replyEventNotifier.value,
        thread: threadSendTarget,
        room: room,
        matrixFilesList: matrixFiles,
        onSendFileCallback: (result) async {
          await handleSendMediaCallback(
            result: result.status,
            pendingText: pendingText,
          );
        },
      );
    }
  }

  Future<void> handleSendMediaCallback({
    required SendMediaWithCaptionStatus result,
    required String pendingText,
  }) async {
    if (result == SendMediaWithCaptionStatus.cancel && pendingText.isNotEmpty) {
      sendController.text = pendingText;
    }
    if (result == SendMediaWithCaptionStatus.done ||
        result == SendMediaWithCaptionStatus.emptyRoom) {
      await _clearDraft();
      replyEventNotifier.value = null;
    }

    scrollDown();
  }

  /// Post-send cleanup shared by the native media, document and camera send
  /// paths: scrolls to the latest message, clears the input bar and its saved
  /// draft, and resets the reply state.
  Future<void> _onMediaSent() async {
    scrollDown();
    sendController.clear();
    await _clearDraft();
    replyEventNotifier.value = null;
  }

  /// Opens the OS-native media picker (PHPicker on iOS, Photo Picker on
  /// Android). Wired to the dedicated image button in the mobile input bar.
  void onPickImageClick() {
    if (schedulingNotifier.value) return;
    pickAndSendMediaNative(
      context,
      room: room,
      caption: sendController.text.isNotEmpty ? sendController.text : null,
      inReplyTo: replyEventNotifier.value,
      thread: threadSendTarget,
      onSendCallback: _onMediaSent,
    );
  }

  /// Handles the mobile input-bar "+" popup menu selection (document / camera).
  void onAttachmentMenuSelected(
    BuildContext context,
    AttachmentMenuAction action,
  ) {
    switch (action) {
      case AttachmentMenuAction.gallery:
        onPickImageClick();
        break;
      case AttachmentMenuAction.document:
        sendFileAction(
          context,
          room: room,
          onSendFileCallback: _onMediaSent,
          inReplyTo: replyEventNotifier.value,
          thread: threadSendTarget,
          popContext: false,
        );
        break;
      case AttachmentMenuAction.camera:
        _pickFromCameraAndSend(context);
        break;
      case AttachmentMenuAction.gif:
        unawaited(_pickGifAndSend(context));
        break;
      case AttachmentMenuAction.drive:
        _addFromDrive(context);
        break;
      case AttachmentMenuAction.poll:
        final roomId = room?.id;
        if (roomId == null) break;
        unawaited(
          const NewPollFlow().run(
            context,
            ref,
            roomId: roomId,
            showLatestMessage: scrollDown,
          ),
        );
        break;
      case AttachmentMenuAction.task:
        _createTaskForRoom();
        break;
    }
  }

  void _createTaskForRoom() {
    final room = this.room;
    if (room == null) return;
    final thread = threadSendTarget;
    final sendText = ref.read(sendTextMessageInteractorProvider);
    unawaited(
      const CreateTaskFlow().run(
        context,
        onCreated: (task) async {
          await sendText.execute(
            room: room,
            text: '${task.title}\n${task.url}',
            thread: thread,
            runsCommands: false,
          );
          if (mounted) scrollDown();
        },
      ),
    );
  }

  /// The room, the reply and the thread are fixed here, when the user taps: a
  /// pick that ends later can only send there.
  void _addFromDrive(BuildContext context) {
    final room = this.room;
    if (room == null) return;
    final inReplyTo = replyEventNotifier.value;
    final thread = threadSendTarget;
    final sendText = ref.read(sendTextMessageInteractorProvider);
    final uploadLimitSource = ref.read(
      driveUploadLimitSourceProvider(room.client),
    );
    // The flow handles its own failures; a program error still surfaces.
    unawaited(
      addFromTwakeDrive(
        context,
        ref: ref,
        actions: DriveImportActions(
          sendLinks: (text) => sendText.execute(
            room: room,
            text: text,
            inReplyTo: inReplyTo,
            thread: thread,
          ),
          onLinksSent: () => _onDriveSent(inReplyTo),
          onFailure: _logDriveFailure,
          whileSigningIn: _whileSigningInToDrive,
          maxAttachmentBytes: uploadLimitSource.read,
          // As the Documents entry does: the files go straight to the upload
          // queue, with no preview dialog.
          sendFiles: (files) => _queueDriveFiles(
            room: room,
            files: files,
            inReplyTo: inReplyTo,
            thread: thread,
          ),
        ),
      ),
    );
  }

  /// The same loading dialog the other chat actions use.
  Future<DrivePickerPreparation?> _whileSigningInToDrive(
    Future<DrivePickerPreparation?> Function() task,
  ) async {
    final dialog = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: task,
    );
    return dialog.result;
  }

  /// A pick that ends in [DrivePickFailure], or a [DriveException] (offline,
  /// a refused link, a slow page, an account switched meanwhile) is an outcome
  /// the data layer already logged where it happened: a warning here, not a
  /// second error. Any other step threw.
  void _logDriveFailure(String step, Object error, StackTrace stackTrace) {
    final message = 'ChatController::addFromDrive: $step failed';
    if (error is DrivePickFailure || error is DriveException) {
      Logs().w(message);
    } else {
      // The stack only: the text of an error can hold a Drive link.
      Logs().e(message, null, stackTrace);
    }
  }

  /// Queues [files] like the "Documents" menu entry does
  /// ([SendFilesMixin.sendFileAction]), with no preview dialog. Each file is
  /// shown in the chat at once from what Drive announced; the upload starts
  /// when its bytes are saved.
  Future<void> _queueDriveFiles({
    required Room room,
    required List<DrivePendingFile> files,
    Event? inReplyTo,
    ThreadSendTarget? thread,
  }) async {
    await ref
        .read(uploadManagerProvider)
        .uploadFileMobile(
          room: room,
          fileInfos: [
            for (final file in files)
              PendingFileInfo(
                file.source.name,
                size: file.source.size,
                customMimeType: file.source.mimeType,
                resolved: file.ready.then(_savedDriveFile),
                retry: () => file.again().then(_savedDriveFile),
              ),
          ],
          inReplyTo: inReplyTo,
          thread: thread,
        );
    // The chat may be gone once the queue answers: nothing to scroll then.
    if (mounted) _onDriveSent(inReplyTo);
  }

  FileInfo _savedDriveFile(DriveDownloadedFile saved) => FileInfo(
    saved.name,
    filePath: saved.path,
    customMimeType: saved.mimeType,
  );

  /// What a Drive pick (links or files) queued: scrolls to it and drops the
  /// reply it answered, unless the user chose another meanwhile. The composer
  /// and its draft are not touched.
  void _onDriveSent(Event? inReplyTo) {
    scrollDown();
    if (replyEventNotifier.value == inReplyTo) replyEventNotifier.value = null;
  }

  Future<void> _pickGifAndSend(BuildContext context) async {
    final room = this.room;
    final downloadGif = ref.read(downloadGifUseCaseProvider);
    final placeholder = ref.read(gifSearchPlaceholderProvider).value;
    if (room == null || downloadGif == null || placeholder == null) return;
    final inReplyTo = replyEventNotifier.value;
    final thread = threadSendTarget;
    final gif = await GifPickerSheet.show(
      context,
      searchPlaceholder: placeholder,
    );
    if (gif == null || !mounted) return;
    await ref
        .read(uploadManagerProvider)
        .uploadFileMobile(
          room: room,
          fileInfos: [const GifPendingFile().startDownload(gif, downloadGif)],
          inReplyTo: inReplyTo,
          thread: thread,
        );
    if (!mounted) return;
    scrollDown();
    if (replyEventNotifier.value == inReplyTo) replyEventNotifier.value = null;
  }

  void _pickFromCameraAndSend(BuildContext context) {
    if (schedulingNotifier.value) return;
    final imagePickerController = ImagePickerGridController(
      AssetCounter(imagePickerMode: ImagePickerMode.single),
    );
    onPressedCamera(context, imagePickerController, (_) async {
      await sendMedia(
        imagePickerController,
        room: room,
        caption: sendController.text.isNotEmpty ? sendController.text : null,
        inReplyTo: replyEventNotifier.value,
        thread: threadSendTarget,
      );
      await _onMediaSent();
    }, popContext: false);
  }

  void onPasteImages(List<MatrixFile> images) {
    if (schedulingNotifier.value) return;
    sendPastedImagesNative(
      context,
      room: room,
      images: images,
      caption: sendController.text.isNotEmpty ? sendController.text : null,
      inReplyTo: replyEventNotifier.value,
      onSendCallback: _onMediaSent,
    );
  }

  @override
  Future<void> pasteClipboardImage(ClipboardReader? clipboardReader) async {
    if (!PlatformInfos.isMobile) {
      return super.pasteClipboardImage(clipboardReader);
    }
    final images = await TwakeClipboard.instance.pasteImagesUsingBytes(
      reader: clipboardReader,
    );
    final pasted = images?.nonNulls.toList() ?? [];
    if (!mounted) return;
    if (pasted.isEmpty) {
      TwakeSnackBar.show(context, L10n.of(context)!.pasteImageFailed);
      return;
    }
    onPasteImages(pasted);
  }

  void _showMediaPicker(BuildContext context) {
    if (schedulingNotifier.value) return;
    final imagePickerController = ImagePickerGridController(
      AssetCounter(imagePickerMode: ImagePickerMode.multiple),
    );

    if (sendController.text.isNotEmpty) {
      _captionsController.text = sendController.text;
    }

    showMediaPickerBottomSheetAction(
      room: room,
      context: context,
      imagePickerGridController: imagePickerController,
      onPickerTypeTap: (action) => onPickerTypeClick(
        type: action,
        room: room,
        context: context,
        onSendFileCallback: scrollDown,
        inReplyTo: replyEventNotifier.value,
        thread: threadSendTarget,
      ),
      onSendTap: () async {
        await sendMedia(
          imagePickerController,
          room: room,
          caption: _captionsController.text,
          inReplyTo: replyEventNotifier.value,
          thread: threadSendTarget,
        );
        scrollDown();
        _captionsController.clear();
        sendController.clear();
        replyEventNotifier.value = null;
      },
      onCameraPicked: (_) async {
        await sendMedia(
          imagePickerController,
          room: room,
          inReplyTo: replyEventNotifier.value,
          thread: threadSendTarget,
        );
        scrollDown();

        await _clearDraft();
        replyEventNotifier.value = null;
      },
      captionController: _captionsController,
      focusSuggestionController: _focusSuggestionController,
      typeAheadKey: _chatMediaPickerTypeAheadKey,
    );
  }

  void onHover(bool isHovered, Event event) {
    if (!responsive.isMobile(context) &&
        !selectMode &&
        !openingPopupMenu.value) {
      focusHover.value = isHovered ? event.eventId : null;
    }
  }

  void _handleStateContextMenu() {
    openingPopupMenu.toggle();
  }

  List<ContextMenuItemChatAction> listHorizontalActionMenuBuilder(Event event) {
    final listAction = event.status.isError
        ? _errorMessageHorizontalActions()
        : _availableMessageHorizontalActions(event);
    return listAction
        .map(
          (action) => ContextMenuItemChatAction(
            action,
            action.getContextMenuItemState(),
          ),
        )
        .toList();
  }

  List<ChatHorizontalActionMenu> _errorMessageHorizontalActions() => [
    ChatHorizontalActionMenu.more,
  ];

  List<ChatHorizontalActionMenu> _availableMessageHorizontalActions(
    Event event,
  ) => [
    if (event.room.canSendReactions) ChatHorizontalActionMenu.reaction,
    if (ThreadRules.canQuoteReply(event)) ChatHorizontalActionMenu.reply,
    ChatHorizontalActionMenu.more,
  ];

  void handleHorizontalActionMenu(
    BuildContext context,
    ChatHorizontalActionMenu actions,
    Event event,
    TapDownDetails tapDownDetails,
  ) {
    switch (actions) {
      case ChatHorizontalActionMenu.reaction:
        handleReactionEmojiAction(context, event, tapDownDetails);
        break;
      case ChatHorizontalActionMenu.reply:
        replyAction(replyTo: event);
        break;
      case ChatHorizontalActionMenu.forward:
        forwardEventsAction(event: event);
        break;
      case ChatHorizontalActionMenu.more:
        handleContextMenuAction(context, event, tapDownDetails);
        break;
    }
  }

  List<ChatContextMenuActions> _getListPopupMenuActions(Event event) =>
      event.status.isError
      ? _errorMessagePopupMenuActions(event)
      : _availableMessagePopupMenuActions(event);

  List<ChatContextMenuActions> _errorMessagePopupMenuActions(Event event) => [
    if (event.isCopyable) ChatContextMenuActions.copyMessage,
    if (event.canDelete) ChatContextMenuActions.delete,
  ];

  List<ChatContextMenuActions> _availableMessagePopupMenuActions(Event event) =>
      [
        ChatContextMenuActions.forward,
        if (event.isCopyable) ChatContextMenuActions.copyMessage,
        if (event.showsCopyLink(isMobile: PlatformInfos.isMobile))
          ChatContextMenuActions.copyLink,
        if (_canCreateTaskFrom(event)) ChatContextMenuActions.createTask,
        if (event.canEditEvents(matrix)) ChatContextMenuActions.edit,
        if (event.room.canReportContent) ChatContextMenuActions.report,
        if (event.room.canPinMessage) ChatContextMenuActions.pinChat,
        if (PlatformInfos.isDesktop && event.hasAttachment)
          ChatContextMenuActions.downloadFile,
        ChatContextMenuActions.select,
        if (event.canDelete) ChatContextMenuActions.delete,
      ];

  List<ContextMenuAction> _mapPopupMenuActionsToContextMenuActions(
    List<ChatContextMenuActions> listActions,
    Event event,
  ) {
    return listActions.map((action) {
      return ContextMenuAction(
        name: action.getTitle(
          context,
          unpin: isUnpinEvent(event),
          isSelected: isSelected(event),
        ),
        icon: action.getIconData(unpin: isUnpinEvent(event)),
        imagePath: action.getImagePath(unpin: isUnpinEvent(event)),
        colorIcon: action.getIconColor(context, event, action),
        styleName: action == ChatContextMenuActions.delete
            ? PopupMenuWidgetStyle.defaultItemTextStyle(
                context,
              )?.merge(TextStyle(color: Theme.of(context).colorScheme.error))
            : null,
      );
    }).toList();
  }

  void _handleClickOnContextMenuItem(
    ChatContextMenuActions action,
    Event event,
  ) {
    switch (action) {
      case ChatContextMenuActions.select:
        onSelectMessage(event);
        break;
      case ChatContextMenuActions.copyMessage:
        event.copy(context, timeline!);
        break;
      case ChatContextMenuActions.copyLink:
        unawaited(copyMessageLinkAction(event));
        break;
      case ChatContextMenuActions.createTask:
        unawaited(createTaskAction(event));
        break;
      case ChatContextMenuActions.pinChat:
        pinEventAction(event);
        break;
      case ChatContextMenuActions.report:
        reportEventAction(event);
        break;
      case ChatContextMenuActions.forward:
        forwardEventsAction(event: event);
        break;
      case ChatContextMenuActions.downloadFile:
        downloadFileAction(context, event);
        break;
      case ChatContextMenuActions.reply:
        replyAction(replyTo: event);
        break;
      case ChatContextMenuActions.delete:
        deleteEventAction(context, event);
        break;
      case ChatContextMenuActions.edit:
        editAction(editEvent: event);
        break;
      case ChatContextMenuActions.jumpToMessage:
        break;
    }
  }

  Future<String?> downloadFileAction(BuildContext context, Event event) async {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return null;
    }
    return await event.saveFile(context);
  }

  void handleContextMenuAction(
    BuildContext context,
    Event event,
    TapDownDetails tapDownDetails,
  ) async {
    final offset = tapDownDetails.globalPosition;
    final listPopupMenuActions = _getListPopupMenuActions(event);
    final listContextMenuActions = _mapPopupMenuActionsToContextMenuActions(
      listPopupMenuActions,
      event,
    );
    _handleStateContextMenu();
    final selectedActionIndex = await showTwakeContextMenu(
      offset: offset,
      context: context,
      listActions: listContextMenuActions,
      onClose: _handleStateContextMenu,
    );

    if (selectedActionIndex != null && selectedActionIndex is int) {
      _handleClickOnContextMenuItem(
        listPopupMenuActions[selectedActionIndex],
        event,
      );
    }
  }

  void handleReactionEmojiAction(
    BuildContext context,
    Event event,
    TapDownDetails tapDownDetails,
  ) async {
    final offset = tapDownDetails.globalPosition;
    final double positionLeftTap = offset.dx;
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final double availableRightSpace = screenWidth - positionLeftTap;
    final double positionBottomTap = offset.dy;
    final double heightScreen = MediaQuery.sizeOf(context).height;
    final double availableBottomSpace = heightScreen - positionBottomTap;
    double? positionLeft;
    double? positionRight;
    double? positionTop;
    double? positionBottom;
    Alignment alignment = Alignment.topLeft;

    if (availableRightSpace < defaultMaxWidthReactionPicker) {
      positionRight = screenWidth - positionLeftTap;
      alignment = Alignment.topRight;
    } else {
      positionLeft = positionLeftTap;
    }

    if (availableBottomSpace < defaultMaxHeightReactionPicker) {
      positionBottom = availableBottomSpace;
    } else {
      positionTop = positionBottomTap;
    }
    _handleStateContextMenu();
    final myReaction = event
        .aggregatedEvents(timeline!, RelationshipTypes.reaction)
        .where(
          (event) =>
              event.senderId == event.room.client.userID &&
              event.type == 'm.reaction',
        )
        .firstOrNull;
    final relatesTo =
        (myReaction?.content as Map<String, dynamic>?)?['m.relates_to'];
    showFullEmojiPickerOnWebNotifier.value = false;
    await showDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: false,
      builder: (dialogContext) => GestureDetector(
        onTap: Navigator.of(dialogContext).pop,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            height: 56,
            width: double.infinity,
            color: Colors.transparent,
            child: Stack(
              children: [
                ValueListenableBuilder(
                  valueListenable: showFullEmojiPickerOnWebNotifier,
                  builder: (context, showFullEmojiPickerOnWeb, child) {
                    return Positioned(
                      left: positionLeft,
                      top: positionTop,
                      bottom: positionBottom,
                      right: positionRight,
                      child: Align(
                        alignment: alignment,
                        child: showFullEmojiPickerOnWeb
                            ? Container(
                                padding: const EdgeInsets.all(12),
                                width: defaultMaxWidthReactionPicker,
                                height: defaultMaxHeightReactionPicker,
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerLowest,
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: TwakeUiShadows.elevation(
                                    8,
                                    brightness: Theme.of(context).brightness,
                                  ),
                                ),
                                child: emoji_mart.EmojiPicker(
                                  emojiData: emojiData,
                                  recentEmoji: getRecentEmoji(),
                                  configuration:
                                      emoji_mart.EmojiPickerConfiguration(
                                        showRecentTab: true,
                                        emojiStyle: Theme.of(
                                          context,
                                        ).textTheme.headlineLarge!,
                                        searchEmptyTextStyle: Theme.of(context)
                                            .textTheme
                                            .labelMedium!
                                            .copyWith(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                            ),
                                        searchEmptyWidget: SvgPicture.asset(
                                          Assets.images.searchEmojiEmpty.path,
                                        ),
                                        searchFocusNode: FocusNode(),
                                      ),
                                  itemBuilder:
                                      (context, emojiId, emoji, callback) {
                                        return MouseRegion(
                                          onHover: (_) {},
                                          child: emoji_mart.EmojiItem(
                                            textStyle: Theme.of(
                                              context,
                                            ).textTheme.headlineLarge!,
                                            onTap: () {
                                              callback(emojiId, emoji);
                                            },
                                            emoji: emoji,
                                          ),
                                        );
                                      },
                                  onEmojiSelected: (emojiId, emoji) async {
                                    Navigator.of(context).pop();
                                    await toggleReactionAction(
                                      emoji: emoji,
                                      emojiId: emojiId,
                                      event: event,
                                    );
                                  },
                                ),
                              )
                            : ReactionsPicker(
                                emojis: AppConfig.emojisDefault,
                                myEmojiReacted: relatesTo?['key'] ?? '',
                                emojiSize: 40,
                                onPickEmojiReactionAction: () {
                                  showFullEmojiPickerOnWebNotifier.value = true;
                                  openingPopupMenu.value = false;
                                },
                                onClickEmojiReactionAction: (emoji) async {
                                  await toggleReactionAction(
                                    emoji: emoji,
                                    event: event,
                                  );
                                },
                              ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ).then((_) {
      openingPopupMenu.value = false;
    });
  }

  void hideKeyboardChatScreen() {
    if (keyboardVisibilityController.isVisible || inputFocus.hasFocus) {
      inputFocus.unfocus();
      rawKeyboardListenerFocusNode.unfocus();
    }
  }

  void clearHighlightedEvent() {
    highlightedEventIdNotifier.value = null;
  }

  void onHideKeyboardAndEmoji() {
    hideKeyboardChatScreen();
    if (!PlatformInfos.isDesktop) {
      showEmojiPickerNotifier.value = false;
    }
  }

  void onPushDetails() async {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return null;
    }
    if (room?.isDirectChat == true) {
      return widget.onChangeRightColumnType?.call(RightColumnType.profileInfo);
    } else {
      return widget.onChangeRightColumnType?.call(
        RightColumnType.groupChatDetails,
      );
    }
  }

  void toggleSearch() {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return;
    }
    widget.onChangeRightColumnType?.call(RightColumnType.search);
  }

  void actionWithClearSelections(Function action) {
    action();
    clearSelectedEvents();
  }

  void onAcceptInvitation() async {
    final l10n = L10n.of(context)!;
    await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () async {
        final waitForRoom = room?.client.waitForRoomInSync(
          room!.id,
          join: true,
        );
        try {
          await room?.join();
        } on MatrixException catch (e, s) {
          Error.throwWithStackTrace(e.toJoinInvitationError(l10n), s);
        }
        await waitForRoom;
      },
    ).then((_) => _tryLoadTimeline());
  }

  void onRejectInvitation(BuildContext context) async {
    final result = await showDialog<DialogRejectInviteResult>(
      context: TwakeApp.routerKey.currentContext ?? context,
      useRootNavigator: PlatformInfos.isDesktop,
      builder: (c) => const DialogRejectInviteWidget(),
    );

    if (result == null) return;

    switch (result) {
      case DialogRejectInviteResult.cancel:
        return;
      case DialogRejectInviteResult.reject:
        await leaveChat(context, room);
        return;
    }
  }

  String get displayInviterName {
    if (room!.isDirectChat) {
      return room!.getLocalizedDisplayname();
    } else {
      return room!.lastEvent?.senderFromMemoryOrFallback.displayName ??
          room!.getLocalizedDisplayname();
    }
  }

  void handlePopBackFromPinnedScreen(Object? popResult) async {
    Logs().d(
      "PinnedEventsController()::handlePopBack(): popResult: $popResult",
    );
    if (popResult is Event) {
      scrollToEventIdAndHighlight(popResult.eventId);
    } else if (popResult is List<Event?>) {
      pinnedEventsController.handlePopBack(
        popResult: popResult,
        client: client,
        threadRootId: threadRootId,
      );
    }
  }

  void _initializePinnedEvents() {
    if (roomId == null) return;
    _getPinnedEvents(client: client, roomId: roomId!, isInitial: true);
  }

  void _getPinnedEvents({
    required Client client,
    required String roomId,
    bool isInitial = false,
    bool isUnpin = false,
    String? eventId,
  }) {
    pinnedEventsController.getPinnedMessageAction(
      client: client,
      roomId: roomId,
      isInitial: isInitial,
      isUnpin: isUnpin,
      eventId: eventId,
      threadRootId: threadRootId,
    );
  }

  void handleDisplayStickyTimestamp(DateTime dateTime) {
    if (_currentChatScrollState.isEndScroll) return;
    _currentDateTimeEvent = dateTime;
    stickyTimestampNotifier.value ??= dateTime;
    if (stickyTimestampNotifier.value?.day != dateTime.day) {
      Logs().d(
        'Chat::handleDisplayStickyTimestamp() StickyTimestampNotifier - ${stickyTimestampNotifier.value}',
      );
      Logs().d(
        'Chat::handleDisplayStickyTimestamp() CurrentDateTimeEvent - $_currentDateTimeEvent',
      );
      _updateStickyTimestampNotifier(dateTime: dateTime);
    }
  }

  bool isInViewPortCondition(
    double deltaTopReversed,
    double deltaBottomReversed,
    double viewPortDimension,
  ) {
    final stickyTimestampHeight =
        stickyTimestampKey.globalPaintBoundsRect?.height ?? 0;
    return deltaTopReversed < -viewPortDimension + stickyTimestampHeight &&
        deltaBottomReversed > -viewPortDimension + stickyTimestampHeight;
  }

  void _handleHideStickyTimestamp() {
    Logs().d('Chat::_handleHideStickyTimestamp() - Hide sticky timestamp');
    _updateStickyTimestampNotifier();
  }

  void handleScrollEndNotification() {
    Logs().d('Chat::handleScrollEndNotification() - End of scroll');
    if (PlatformInfos.isMobile) {
      _timestampTimer?.cancel();
      _currentChatScrollState = ChatScrollState.endScroll;
      _timestampTimer = Timer(
        _delayHideStickyTimestampHeader,
        _handleHideStickyTimestamp,
      );
    }
  }

  void handleScrollStartNotification() {
    Logs().d('Chat::handleScrollStartNotification() - Start of scroll');
    if (PlatformInfos.isMobile) _timestampTimer?.cancel();
    _currentChatScrollState = ChatScrollState.startScroll;

    _bottomPin.onScrollStart();
  }

  void handleScrollUpdateNotification() {
    _currentChatScrollState = ChatScrollState.scrolling;
  }

  List<String> get getEventTypeToFilterUnnecessaryEvent =>
      EventTypeRules.messageContentTypes.toList();

  Future<void> _tryRequestHistory({int? loadAttempt}) async {
    if (timeline == null) return;

    // Jump-to-event owns the timeline window; do not expand history or keep
    // the opening state on Loading while a programmatic scroll is in flight.
    if (_isProgrammaticScrolling) {
      _updateOpeningChatViewStateNotifier(ViewEventListSuccess());
      return;
    }

    final timelineAtStart = timeline;
    final allMembershipEvents = timeline!.events.every(
      (event) => event.type == EventTypes.RoomMember,
    );

    final visibleEvents = timeline!.events
        .where((event) => event.isVisibleInGui)
        .toList();
    final canRequestHistory = visibleEvents.length < _defaultEventCountDisplay;

    // Log only when the room's lastEvent is absent — that's the actual anomaly.
    final lastEventId = room?.lastEvent?.eventId;
    final lastEventInTimeline =
        lastEventId != null &&
        timeline!.events.any((e) => e.eventId == lastEventId);
    if (lastEventId != null && !lastEventInTimeline) {
      Logs().d(
        '${SentryTrackedEvents.missingLastMessage.message}: '
        '_tryRequestHistory() lastEvent absent from timeline '
        '(lastEventId=$lastEventId, visibleEvents=${visibleEvents.length}, '
        'canRequestHistory=$canRequestHistory)',
      );
    }

    if (allMembershipEvents || canRequestHistory) {
      try {
        if (!await requestHistory(historyCount: _defaultEventCountDisplay)) {
          return;
        }
        Logs().v('Chat::_tryRequestHistory():: Try request history success');
        // Search jump may have replaced the timeline mid-await. Do not keep
        // requesting on the new contextual window (room-C failure mode).
        if (!mounted ||
            _isProgrammaticScrolling ||
            timeline == null ||
            !identical(timeline, timelineAtStart)) {
          return;
        }
        if (allMembershipEvents) {
          await requestHistory(
            historyCount: _defaultEventCountDisplay,
            filter: StateFilter(
              lazyLoadMembers: true,
              types: getEventTypeToFilterUnnecessaryEvent,
            ),
          );
        }
      } catch (e) {
        Logs().e('Chat::_tryRequestHistory():: Error - $e');
      } finally {
        // Always unblock ChatEventList when history finishes, even if a
        // jump holds `_isProgrammaticScrolling` (otherwise the view can
        // stay on Loading while a small-timeline jump waits for Success).
        if (mounted &&
            (loadAttempt == null || loadAttempt == _loadTimelineAttempt)) {
          _updateOpeningChatViewStateNotifier(ViewEventListSuccess());
        }
      }
    } else {
      _updateOpeningChatViewStateNotifier(ViewEventListSuccess());
    }
  }

  void _updateOpeningChatViewStateNotifier(ViewEventListUIState state) {
    _loadTimelineTimer?.cancel();
    if (state is ViewEventListLoading) {
      _loadTimelineTimer = Timer(_loadTimelineTimeLimit, () {
        if (openingChatViewStateNotifier.value is ViewEventListLoading) {
          _showLoadTimelineFailure();
        }
      });
    }
    try {
      openingChatViewStateNotifier.value = state;
    } on FlutterError catch (e) {
      Logs().e('Chat::_updateViewEventListNotifier():: FlutterError - $e');
    }
  }

  void _requestInputFocus() {
    if (mounted && !inputFocus.hasPrimaryFocus) {
      inputFocus.requestFocus();
    }
  }

  void _updateReplyEvent({Event? event}) {
    try {
      replyEventNotifier.value = event;
    } on FlutterError catch (e) {
      Logs().e('Chat::_updateReplyEvent():: FlutterError: $e', e.stackTrace);
    }
  }

  void _addSelectEvent(List<Event> events) {
    setState(() {
      selectedEvents.addAll(events);
    });
  }

  void _removeSelectEvent(Event events) {
    setState(() {
      selectedEvents.remove(events);
    });
  }

  void _clearSelectEvent() {
    if (selectedEvents.isEmpty) return;
    setState(() {
      selectedEvents.clear();
    });
  }

  void _listenRoomUpdateEvent() {
    if (room == null) return;
    onUpdateEventStreamSubcription = client.onEvent.stream.listen((
      eventUpdate,
    ) async {
      Logs().d(
        'Chat::_listenRoomUpdateEvent():: Event Update Content ${eventUpdate.content}',
      );
      if (room?.id != eventUpdate.roomID) return;
      if (eventUpdate.type == EventUpdateType.timeline &&
          eventUpdate.content['sender'] == room?.client.userID) {
        _readScheduledMessagesOnArrival(room!);
      }
      if (eventUpdate.isPinnedEventsHasChanged) {
        eventUpdate.updatePinnedMessage(
          onPinnedMessageUpdated: _handlePinnedMessageCallBack,
        );
      } else if (isPinnedEventDeleted(eventUpdate)) {
        final events = room!.pinnedEventIds
          ..removeWhere(
            (oldEvent) => oldEvent == eventUpdate.content['redacts'],
          );
        try {
          await room!.setPinnedEvents(events);
        } catch (e) {
          Logs().e('Chat::_listenRoomUpdateEvent():: Error - $e');
        }
      }
    });
  }

  bool isPinnedEventDeleted(EventUpdate eventUpdate) {
    return eventUpdate.content['type'] == EventTypes.Redaction &&
        room?.pinnedEventIds.contains(eventUpdate.content['redacts']) == true;
  }

  void _handlePinnedMessageCallBack({
    required bool isInitial,
    required bool isUnpin,
    String? eventId,
  }) {
    if (roomId == null) return;
    Logs().d('Chat::_handlePinnedMessageCallBack():: eventId - $eventId');
    _getPinnedEvents(
      client: client,
      roomId: roomId!,
      isInitial: isInitial,
      isUnpin: isUnpin,
      eventId: eventId,
    );
  }

  void _updateStickyTimestampNotifier({DateTime? dateTime}) {
    try {
      stickyTimestampNotifier.value = dateTime;
    } on FlutterError catch (e) {
      Logs().e('Chat::_updateStickyTimestampNotifier():: FlutterError - $e');
    }
  }

  bool get hasActionAppBarMenu => _getListActionAppBarMenu().isNotEmpty;

  void handleAppbarMenuAction(
    BuildContext context,
    TapDownDetails tapDownDetails,
  ) async {
    if (audioRecordStateNotifier.value != AudioRecordState.initial) {
      preventActionWhileRecordingMobile(context: context);
      return null;
    }
    final offset = tapDownDetails.globalPosition;
    final listAppBarActions = _getListActionAppBarMenu();
    final listContextMenuActions = _mapAppbarMenuActionToContextMenuAction(
      listAppBarActions,
    );

    final selectedActionIndex = await showTwakeContextMenu(
      offset: offset,
      context: context,
      listActions: listContextMenuActions,
    );

    if (selectedActionIndex != null && selectedActionIndex is int) {
      final selectedAction = listAppBarActions[selectedActionIndex];
      onSelectedAppBarActions(selectedAction);
    }
  }

  List<ChatAppBarActions> _getListActionAppBarMenu() {
    return selectMode
        ? _getListActionAppbarMenuSelectMode()
        : _getListActionAppbarMenuNormal();
  }

  List<ChatAppBarActions> _getListActionAppbarMenuSelectMode() {
    return [
      if (PlatformInfos.isAndroid) ...[
        if (selectedEvents.length == 1 &&
            selectedEvents.first.hasAttachment &&
            !selectedEvents.first.isVideoOrImage)
          ChatAppBarActions.saveToDownload,
      ],
      if (selectedEvents.length == 1 &&
          selectedEvents.first.isVideoOrImage &&
          PlatformInfos.isMobile)
        ChatAppBarActions.saveToGallery,
      // Both act on one message.
      if (selectedEvents.length == 1) ...[
        ChatAppBarActions.info,
        ChatAppBarActions.report,
      ],
    ];
  }

  List<ChatAppBarActions> _getListActionAppbarMenuNormal() {
    return ChatAppBarActions.normalMode(
      isSupportChat: isSupportChat,
      isThread: isThread,
    );
  }

  List<ContextMenuAction> _mapAppbarMenuActionToContextMenuAction(
    List<ChatAppBarActions> listAction,
  ) {
    return listAction.map((action) {
      return ContextMenuAction(
        name: action.getTitle(context),
        icon: action.getIcon(),
        colorIcon: action.getColorIcon(context),
        styleName: action == ChatAppBarActions.leaveGroup
            ? PopupMenuWidgetStyle.defaultItemTextStyle(
                context,
              )?.copyWith(color: action.getColorIcon(context))
            : null,
      );
    }).toList();
  }

  void onSelectedAppBarActions(ChatAppBarActions action) {
    switch (action) {
      case ChatAppBarActions.saveToDownload:
        actionWithClearSelections(
          () =>
              saveSelectedEventToDownloadAndroid(context, selectedEvents.first),
        );
        break;
      case ChatAppBarActions.saveToGallery:
        actionWithClearSelections(
          () => saveSelectedEventToGallery(context, selectedEvents.first),
        );
        break;
      case ChatAppBarActions.info:
        actionWithClearSelections(
          () => showEventInfo(context, selectedEvents.single),
        );
        break;
      case ChatAppBarActions.report:
        actionWithClearSelections(
          () => reportEventAction(selectedEvents.single),
        );
        break;
      case ChatAppBarActions.jumpToDate:
        unawaited(jumpToDate());
        break;
      case ChatAppBarActions.jumpToStart:
        unawaited(jumpToStart());
        break;
      case ChatAppBarActions.leaveGroup:
        leaveChat(context, room);
        break;
    }
  }

  void onDisplayEmojiReaction() {
    showEmojiPickerNotifier.value = true;
  }

  void onHideEmojiReaction() {
    showEmojiPickerNotifier.value = false;
    if (inputFocus.hasFocus) {
      FocusScope.of(context).requestFocus(inputFocus);
    }
  }

  void handleOnTapMoreButtonOnWeb(
    BuildContext context,
    Event event,
    TapDownDetails tapDownDetails,
    double chatScreenWidth,
  ) async {
    final offset = tapDownDetails.globalPosition;
    final double positionLeftTap = offset.dx;
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final double availableRightSpace = screenWidth - positionLeftTap;
    final double availableRightSpaceWithChatScreenWidth =
        chatScreenWidth - positionLeftTap;
    final double positionBottomTap = offset.dy;
    final double heightScreen = MediaQuery.sizeOf(context).height;
    final double availableBottomSpace = heightScreen - positionBottomTap;
    double? positionLeft;
    double? positionRight;
    double? positionTop;
    double? positionBottom;
    Alignment alignment = Alignment.topLeft;

    if (availableRightSpace < defaultMaxWidthReactionPicker ||
        availableRightSpaceWithChatScreenWidth < 0) {
      positionRight = screenWidth - positionLeftTap;
      alignment = Alignment.topRight;
    } else if (availableRightSpace < defaultMaxWidthReactionPicker ||
        availableRightSpaceWithChatScreenWidth > 0) {
      positionRight = screenWidth - positionLeftTap;
    } else {
      positionLeft = positionLeftTap;
    }

    if (availableBottomSpace < defaultMaxHeightReactionPicker) {
      positionBottom = availableBottomSpace;
    } else {
      positionTop = positionBottomTap;
    }
    _handleStateContextMenu();
    final myReaction = event
        .aggregatedEvents(timeline!, RelationshipTypes.reaction)
        .where(
          (event) =>
              event.senderId == event.room.client.userID &&
              event.type == 'm.reaction',
        )
        .firstOrNull;
    final relatesTo =
        (myReaction?.content as Map<String, dynamic>?)?['m.relates_to'];
    showFullEmojiPickerOnWebNotifier.value = false;
    final canReact = event.room.canSendReactions;
    final listPopupMenuActions = [
      ChatContextMenuActions.select,
      if (ThreadRules.canQuoteReply(event)) ChatContextMenuActions.reply,
      if (event.status.isAvailable) ChatContextMenuActions.forward,
      if (event.canEditEvents(matrix)) ChatContextMenuActions.edit,
      if (event.isCopyable) ChatContextMenuActions.copyMessage,
      if (event.showsCopyLink(isMobile: PlatformInfos.isMobile))
        ChatContextMenuActions.copyLink,
      if (_canCreateTaskFrom(event)) ChatContextMenuActions.createTask,
      if (event.room.canReportContent) ChatContextMenuActions.report,
      ChatContextMenuActions.pinChat,
      if (PlatformInfos.isDesktop && event.hasAttachment)
        ChatContextMenuActions.downloadFile,
      if (event.canRedact) ChatContextMenuActions.delete,
    ];
    final listContextMenuActions = _mapPopupMenuActionsToContextMenuActions(
      listPopupMenuActions,
      event,
    );
    await showDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: false,
      builder: (dialogContext) => GestureDetector(
        onTap: Navigator.of(dialogContext).pop,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            height: 56,
            width: double.infinity,
            color: Colors.transparent,
            child: Stack(
              children: [
                ValueListenableBuilder(
                  valueListenable: showFullEmojiPickerOnWebNotifier,
                  builder: (context, showFullEmojiPickerOnWeb, child) {
                    return Positioned(
                      left: positionLeft,
                      top: positionTop,
                      bottom: positionBottom,
                      right: positionRight,
                      child: Align(
                        alignment: alignment,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (canReact)
                              showFullEmojiPickerOnWeb
                                  ? Container(
                                      padding: const EdgeInsets.all(12),
                                      width: 326,
                                      height: 360,
                                      decoration: BoxDecoration(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.surfaceContainerLowest,
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: TwakeUiShadows.elevation(
                                          8,
                                          brightness: Theme.of(
                                            context,
                                          ).brightness,
                                        ),
                                      ),
                                      child: emoji_mart.EmojiPicker(
                                        emojiData: emojiData,
                                        recentEmoji: getRecentEmoji(),
                                        configuration:
                                            emoji_mart.EmojiPickerConfiguration(
                                              showRecentTab: true,
                                              emojiStyle: Theme.of(
                                                context,
                                              ).textTheme.headlineLarge!,
                                              searchEmptyTextStyle:
                                                  Theme.of(context)
                                                      .textTheme
                                                      .labelMedium!
                                                      .copyWith(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                              searchEmptyWidget:
                                                  SvgPicture.asset(
                                                    Assets
                                                        .images
                                                        .searchEmojiEmpty
                                                        .path,
                                                  ),
                                              searchFocusNode: FocusNode(),
                                            ),
                                        itemBuilder:
                                            (
                                              context,
                                              emojiId,
                                              emoji,
                                              callback,
                                            ) {
                                              return MouseRegion(
                                                onHover: (_) {},
                                                child: emoji_mart.EmojiItem(
                                                  textStyle: Theme.of(
                                                    context,
                                                  ).textTheme.headlineLarge!,
                                                  onTap: () {
                                                    callback(emojiId, emoji);
                                                  },
                                                  emoji: emoji,
                                                ),
                                              );
                                            },
                                        onEmojiSelected:
                                            (emojiId, emoji) async {
                                              Navigator.of(context).pop();
                                              await toggleReactionAction(
                                                emoji: emoji,
                                                emojiId: emojiId,
                                                event: event,
                                              );
                                            },
                                      ),
                                    )
                                  : ReactionsPicker(
                                      emojis: AppConfig.emojisDefault,
                                      myEmojiReacted: relatesTo?['key'] ?? '',
                                      emojiSize: 40,
                                      onPickEmojiReactionAction: () {
                                        showFullEmojiPickerOnWebNotifier.value =
                                            true;
                                        openingPopupMenu.value = false;
                                      },
                                      onClickEmojiReactionAction:
                                          (emoji) async {
                                            await toggleReactionAction(
                                              emoji: emoji,
                                              event: event,
                                            );
                                          },
                                    ),
                            if (canReact) const SizedBox(height: 8),
                            Offstage(
                              offstage: showFullEmojiPickerOnWeb,
                              child: Card(
                                elevation: TwakeContextMenuStyle.menuElevation,
                                margin: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    TwakeContextMenuStyle.menuBorderRadius,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    TwakeContextMenuStyle.menuBorderRadius,
                                  ),
                                  child: Material(
                                    color:
                                        TwakeContextMenuStyle.defaultMenuColor(
                                          context,
                                        ),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minWidth:
                                            TwakeContextMenuStyle.menuMinWidth,
                                        maxWidth:
                                            TwakeContextMenuStyle.menuMaxWidth,
                                      ),
                                      child: IntrinsicWidth(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: TwakeContextMenuStyle
                                                .defaultVerticalPadding,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: listContextMenuActions
                                                .map(
                                                  (
                                                    action,
                                                  ) => ContextMenuActionItemWidget(
                                                    action: action,
                                                    closeMenuAction: () {
                                                      Navigator.of(
                                                        dialogContext,
                                                      ).pop();
                                                      _handleClickOnContextMenuItem(
                                                        listPopupMenuActions[listContextMenuActions
                                                            .indexOf(action)],
                                                        event,
                                                      );
                                                    },
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ).then((_) {
      openingPopupMenu.value = false;
    });
  }

  void listenIgnoredUser() {
    isBlockedUserNotifier.value =
        room?.isDirectChat == true &&
        client.ignoredUsers.contains(user?.id ?? '');
    ignoredUsersStreamSub = client.ignoredUsersStream.listen((value) {
      isBlockedUserNotifier.value =
          room?.isDirectChat == true &&
          client.ignoredUsers.contains(user?.id ?? '');
    });
  }

  void _listenUnreadMentionSyncChanges() {
    _unreadMentionSyncSubscription = client.onSync.stream
        .where(
          (sync) =>
              sync.changesPushRules ||
              sync.changesDeletedChats ||
              (roomId != null && sync.changesFullyRead(roomId!)),
        )
        .listen((_) {
          if (mounted) setState(() => _timelineRevision++);
        });
  }

  StreamSubscription? keyboardVisibilitySubscription;

  void onLongPressAudioRecordInMobile() {
    handleLongPressAudioRecordInMobile(context: context);
  }

  @override
  Future<bool> ensureMicrophonePermission(
    BuildContext context,
    AudioRecorder recorder,
  ) async {
    if (!PlatformInfos.isMobile) {
      return super.ensureMicrophonePermission(context, recorder);
    }
    final status = await handleLongPressAudioRecordInMobile(context: context);
    if (status == PermissionStatus.granted) return true;
    if (status != PermissionStatus.permanentlyDenied && context.mounted) {
      TwakeSnackBar.show(context, L10n.of(context)!.callErrorMediaFailed);
    }
    return false;
  }

  /// Chat-scoped voice **recording** (mic) vs Matrix-scoped voice **playback**.
  ///
  /// On mobile, [MatrixState.audioPlayer] keeps playing after leaving the chat
  /// (background playback). Do not stop/dispose it here. The web recorder and
  /// recording UI notifiers are Chat-scoped and must always be torn down.
  ///
  /// A thread screen shares the room's player: closing it must not stop the
  /// playback of the room screen below.
  void disposeAudioPlayer() {
    disposeAudioMixin();

    if (PlatformInfos.isMobile || isThread) {
      return;
    }

    matrix?.audioPlayer.stop();
    matrix?.audioPlayer.clearAudioSources();
    matrix?.voiceMessageEvent.value = null;
  }

  /// A screen covered by another one (a thread over its room) or closed does
  /// not go on with its run.
  bool get _isFrontScreen =>
      mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  VoiceAutoplayController get _voiceAutoplay => ref.read(
    voiceAutoplayControllerProvider(widget.roomId, threadRootId).notifier,
  );

  void _findNextVoiceMessage(String eventId) {
    if (!_isFrontScreen) return;
    final shown = eventsToDisplay.reversed
        .where(isEventVisible)
        .map(
          (event) => ShownMessage(
            eventId: event.eventId,
            isVoiceMessage: event.isVoiceMessage,
          ),
        )
        .toList();
    unawaited(_voiceAutoplay.findNext(eventId, shown: shown));
  }

  bool _isQueued(String eventId) =>
      ref.read(voiceAutoplayControllerProvider(widget.roomId, threadRootId)) ==
      VoiceAutoplayState.next(eventId);

  Future<void> _playNextVoiceMessage(String eventId) async {
    final autoplay = _voiceAutoplay;
    try {
      final event = await room?.getEventById(eventId);
      final matrix = this.matrix;
      if (!_isFrontScreen || event == null || matrix == null) return;
      // A newer run started, or the user started another audio, meanwhile.
      if (!_isQueued(eventId) || matrix.voiceMessageEvent.value != null) {
        return;
      }
      await playVoiceMessage(
        context,
        matrix,
        event,
        canStart: () => _isFrontScreen,
        onEnded: () => autoplay.voiceMessageEnded(event.eventId),
      );
    } on Exception catch (e, s) {
      Logs().e('Chat::_playNextVoiceMessage', e, s);
    }
  }

  /// Sync playback UI with [MatrixState.audioPlayer] after [matrix] is ready.
  ///
  /// On mobile, if a voice message is already playing (user left another chat
  /// mid-playback), leave it running. On web, stop the previous player.
  void initAudioPlayer() {
    if (matrix?.audioPlayer.playing == true) {
      if (!PlatformInfos.isMobile) {
        matrix?.audioPlayer
          ?..stop()
          ..dispose();
      }
      // On mobile, keep audio playing and return early
      return;
    }
    if (matrix?.voiceMessageEvent != null) {
      matrix?.voiceMessageEvent.value = null;
    }

    if (matrix?.currentAudioStatus.value != AudioPlayerStatus.notDownloaded) {
      matrix?.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
    }
  }

  void _listenOnJumpToEventFromSearch() {
    _jumpToEventFromSearchSubscription = widget.jumpToEventStream?.listen((
      eventId,
    ) {
      Logs().d(
        'Chat::_listenOnJumpToEventFromSearch(): Jump to eventId from search: $eventId',
      );
      scrollToEventIdAndHighlight(eventId);
    });
  }

  @override
  void onSendFileCallback() => scrollDown();

  void _emojiPickerListener() {
    if (!showEmojiPickerComposerNotifier.value) {
      searchEmojiFocusNode.unfocus();
      if (!inputFocus.hasFocus) {
        inputFocus.requestFocus();
      }
    } else {
      inputFocus.unfocus();
      searchEmojiFocusNode.requestFocus();
    }
  }

  @override
  void initState() {
    super.initState();
    _getRecentReactions = ref.read(getRecentReactionsUseCaseProvider);
    ref.listenManual(
      messageTranslationControllerProvider(widget.roomId),
      (_, _) {},
    );
    _initializePinnedEvents();
    _listenOnJumpToEventFromSearch();
    registerPasteShortcutListeners();
    keyboardVisibilitySubscription = keyboardVisibilityController.onChange
        .listen(_keyboardListener);
    scrollController.addListener(_updateScrollController);
    _loadDraft();
    _tryLoadTimeline();
    sendController.addListener(updateInputTextNotifier);
    initAutoMarkAsReadMixin();
    _lifecycleListener = AppLifecycleListener(
      onResume: _markLatestReadIfAtBottom,
    );
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (room == null) {
        return const ErrorRoute().go(context);
      }
      _handleReceivedShareFiles();
      _listenRoomUpdateEvent();
      _listenUnreadMentionSyncChanges();
      if (!isThread) _listenScheduling(room!);
      unawaited(_checkSchedulingSupport());
      // The thread screen shows no presence (its app bar is the thread one),
      // but its composer needs the participants (mentions, possibly opened by
      // deep link with no room Chat) and the blocked state of a DM.
      await _requestParticipants();
      listenIgnoredUser();
      // A thread opened over the room must not stop its voice message.
      if (!isThread) initAudioPlayer();
    });
    _voiceAutoplaySubscription = ref.listenManual(
      voiceAutoplayControllerProvider(widget.roomId, threadRootId),
      (_, next) {
        switch (next) {
          case VoiceAutoplayEnded(:final eventId):
            _findNextVoiceMessage(eventId);
          case VoiceAutoplayNext(:final eventId):
            unawaited(_playNextVoiceMessage(eventId));
          case VoiceAutoplayIdle():
            break;
        }
      },
    );
    showEmojiPickerComposerNotifier.addListener(_emojiPickerListener);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    matrix = Matrix.of(context);
    // Depend on GoRouterState so same-room `?event=` navigations notify
    // this State (web previously only read html.window and never rebuilt).
    _scheduleJumpToUrlEventIfNeeded(source: 'didChangeDependencies');
    // The thread screen above this room may just have closed.
    _markLatestReadIfAtBottom();
  }

  @override
  void didUpdateWidget(covariant Chat oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleJumpToUrlEventIfNeeded(source: 'didUpdateWidget');
  }

  /// Jump when the route's `?event=` target is new (search / deep link).
  ///
  /// Always resolves the **latest** URL event at jump time so rapid
  /// same-room clicks coalesce instead of aborting without scrolling.
  void _scheduleJumpToUrlEventIfNeeded({required String source}) {
    final highlightEventId = _eventIdFromLocation();
    if (highlightEventId == null) return;
    if (highlightEventId == _lastHighlightedEventId) return;
    // Already waiting / jumping for this URL target.
    if (highlightEventId == _pendingUrlJumpEventId) return;

    Logs().d(
      'Chat::_scheduleJumpToUrlEventIfNeeded($source) - Event to '
      'highlight from URL: $highlightEventId',
    );

    _pendingUrlJumpEventId = highlightEventId;

    if (isThread) {
      unawaited(_jumpToThreadReply(highlightEventId));
      return;
    }

    // Timeline already up: jump immediately (no post-frame abort race).
    if (timeline != null && timeline!.events.isNotEmpty) {
      unawaited(scrollToEventId(highlightEventId, highlight: true));
      return;
    }

    unawaited(_waitForTimelineThenJumpToUrlEvent(highlightEventId));
  }

  Future<void> _waitForTimelineThenJumpToUrlEvent(
    String scheduledEventId,
  ) async {
    var attempts = 0;
    const maxWaitAttempts = 30;

    while (attempts < maxWaitAttempts && mounted) {
      await SchedulerBinding.instance.endOfFrame;
      if (!mounted) return;

      // A newer URL target replaced this wait loop.
      if (_pendingUrlJumpEventId != scheduledEventId) return;

      final latestUrlEvent = _eventIdFromLocation();
      if (latestUrlEvent == null) {
        if (_pendingUrlJumpEventId == scheduledEventId) {
          _pendingUrlJumpEventId = null;
        }
        return;
      }

      // Already jumping / done for the current URL target.
      if (latestUrlEvent == _lastHighlightedEventId) {
        if (_pendingUrlJumpEventId == scheduledEventId) {
          _pendingUrlJumpEventId = null;
        }
        return;
      }

      if (timeline != null && timeline!.events.isNotEmpty) {
        Logs().d(
          'Chat::_waitForTimelineThenJumpToUrlEvent(): Timeline ready '
          'after $attempts frames → $latestUrlEvent',
        );
        await scrollToEventId(latestUrlEvent, highlight: true);
        return;
      }

      attempts++;
    }

    if (!mounted) return;
    if (_pendingUrlJumpEventId != scheduledEventId) return;

    // The frame-polling budget ran out — this can happen on a slow network
    // load. Fall back to the load future itself instead of abandoning the
    // jump, so the URL's `?event=` still resolves once loading finishes.
    final pendingLoad = loadTimelineFuture;
    if (pendingLoad != null) {
      await pendingLoad.catchError((_) {});
      if (!mounted || _pendingUrlJumpEventId != scheduledEventId) return;
      final latestUrlEvent = _eventIdFromLocation();
      if (latestUrlEvent != null &&
          timeline != null &&
          timeline!.events.isNotEmpty) {
        _pendingUrlJumpEventId = null;
        Logs().d(
          'Chat::_waitForTimelineThenJumpToUrlEvent(): Timeline ready '
          'after load future → $latestUrlEvent',
        );
        await scrollToEventId(latestUrlEvent, highlight: true);
        return;
      }
    }

    _pendingUrlJumpEventId = null;
    final latestUrlEvent = _eventIdFromLocation();
    Logs().w(
      'Chat::_waitForTimelineThenJumpToUrlEvent(): Timeline not ready '
      'after $maxWaitAttempts frames (event=$latestUrlEvent)',
    );
  }

  /// Thread screen opened on a reply: loads pages until it is there, scrolls
  /// to it and highlights it.
  Future<void> _jumpToThreadReply(String eventId) async {
    _lastHighlightedEventId = eventId;
    await _threadReady.future;
    if (!mounted) return;
    try {
      while (mounted &&
          !eventsToDisplay.any((e) => e.eventId == eventId) &&
          canRequestHistory) {
        await _loadMoreThreadReplies();
      }
    } catch (e, s) {
      // A failed page must not be retried forever: stop, the reply stays unknown.
      Logs().w('Unable to reach the reply in the thread', e, s);
    }
    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    _pendingUrlJumpEventId = null;
    await scrollToThreadEvent(eventId);
  }

  /// Scrolls the thread screen to an event already loaded in it.
  Future<void> scrollToThreadEvent(String eventId) async {
    final index = eventsToDisplay.indexWhere((e) => e.eventId == eventId);
    if (index < 0 || !scrollController.hasClients) return;
    await scrollController.scrollToIndex(
      index + 1,
      preferPosition: AutoScrollPosition.middle,
    );
    // Same soft tint as main's jump (#3588), cleared on the next touch.
    highlightedEventIdNotifier.value = eventId;
    unawaited(
      scrollController.highlight(index + 1, highlightDuration: Duration.zero),
    );
  }

  /// Prefers [GoRouterState] so this State rebuilds when `?event=` changes.
  String? _eventIdFromLocation() {
    return ThreadRules.highlightEventIdFromUri(
      GoRouterState.of(context).uri,
      isThread: isThread,
    );
  }

  @override
  void dispose() {
    // Invalidate in-flight jump/highlight so a slow previous room cannot
    // complete against a disposed controller after navigating away.
    _scrollGeneration++;
    schedulingNotifier.dispose();
    unregisterPasteShortcutListeners();
    disposeAutoMarkAsReadMixin();
    _threadTimelineSubscription?.close();
    _threadTimelineSubscription = null;
    if (!_threadOpened.isCompleted) _threadOpened.complete();
    if (!_threadReady.isCompleted) _threadReady.complete();
    _lifecycleListener?.dispose();
    _voiceAutoplaySubscription?.close();
    timeline?.cancelSubscriptions();
    timeline = null;

    // Evict decoded images from Flutter's image cache on chat close.
    //
    // Trade-off: this is a global eviction — avatars and images from other
    // screens are also cleared. However, Flutter's default LRU policy alone
    // is insufficient here: a dense room (200+ messages with photos) can
    // accumulate 50–100 decoded bitmaps well above 80MB before LRU starts
    // evicting, since eviction only triggers when new images are added.
    // On iOS (no swap), this causes OOM kills. The dispose() fires after
    // navigation has already occurred, so the visibility window where other
    // screens are affected is minimal.
    //
    // TODO: replace with per-room selective eviction via ImageProvider.evict()
    // once MXC image providers are tracked at the room level.
    //
    // A thread Chat sits on top of the room Chat, which is still on screen:
    // it must not empty the cache of the room underneath.
    if (!isThread) {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      MxcImageCacheManager.instance.evictRoom(widget.roomId);
    }

    inputFocus.dispose();
    searchEmojiFocusNode.dispose();
    composerDebouncer.cancel();
    _bottomPin.dispose();
    focusSuggestionController.dispose();
    _focusSuggestionController.dispose();
    _jumpToEventIdSubscription?.cancel();
    _jumpToEventFromSearchSubscription?.cancel();
    _unreadMentionSyncSubscription?.cancel();
    pinnedEventsController.dispose();
    _captionsController.dispose();
    scrollController.removeListener(_updateScrollController);
    scrollController.dispose();
    keyboardFocus.dispose();
    chatFocusNode.dispose();
    rawKeyboardListenerFocusNode.dispose();
    suggestionScrollController.dispose();
    sendController.removeListener(updateInputTextNotifier);
    sendController.dispose();
    suggestionsController.dispose();
    stickyTimestampNotifier.dispose();
    _loadTimelineTimer?.cancel();
    openingChatViewStateNotifier.dispose();
    draggingNotifier.dispose();
    showEmojiPickerNotifier.dispose();
    pinnedMessageScrollController.dispose();
    onUpdateEventStreamSubcription?.cancel();
    keyboardVisibilitySubscription?.cancel();
    replyEventNotifier.dispose();
    showFullEmojiPickerOnWebNotifier.dispose();
    showEmojiPickerComposerNotifier.removeListener(_emojiPickerListener);
    showEmojiPickerComposerNotifier.dispose();
    disposeUnblockUserSubscription();
    isBlockedUserNotifier.dispose();
    ignoredUsersStreamSub?.cancel();
    sendingClient = null;
    showScrollDownButtonNotifier.dispose();
    editEventNotifier.dispose();
    focusHover.dispose();
    highlightedEventIdNotifier.dispose();
    disposeAudioPlayer();
    super.dispose();
  }

  @override
  final TextEditingController sendController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    _threadUnreadStore = ref.watch(threadUnreadStoreProvider(client));
    return ChatView(this);
  }
}

enum EmojiPickerType { reaction, keyboard }
