import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_member_picker/selected_user_notifier.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/assign_roles_role_picker.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/role_picker_type_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_members_page.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/files/chat_details_files_page.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/links/chat_details_links_page.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/media/chat_details_media_page.dart';
import 'package:twake_chat/pages/chat_details/room_members_controller.dart';
import 'package:twake_chat/pages/chat_details/room_members_state.dart';
import 'package:twake_chat/pages/invitation_selection/invitation_selection.dart';
import 'package:twake_chat/pages/invitation_selection/invitation_selection_web.dart';
import 'package:twake_chat/presentation/enum/chat/chat_details_screen_enum.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/presentation/extensions/event_update_extension.dart';
import 'package:twake_chat/presentation/extensions/room_summary_extension.dart';
import 'package:twake_chat/presentation/mixins/handle_video_download_mixin.dart';
import 'package:twake_chat/presentation/mixins/play_video_action_mixin.dart';
import 'package:twake_chat/presentation/model/chat_details/chat_details_page_model.dart';
import 'package:twake_chat/presentation/same_type_events_builder/same_type_events_controller.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/shared_timeline_loader.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/logging/sentry_tracked_events.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/scroll_controller_extension.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/room_meetings_page.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/room_meetings_controller.dart';
import 'package:twake_chat/widgets/twake_cupertino_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_adaptive_scaffold/flutter_adaptive_scaffold.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';

mixin ChatDetailsTabMixin<T extends ConsumerStatefulWidget>
    on
        ConsumerState<T>,
        TickerProviderStateMixin<T>,
        HandleVideoDownloadMixin,
        PlayVideoActionMixin {
  final GlobalKey<NestedScrollViewState> nestedScrollViewState = GlobalKey();

  final responsive = getIt.get<ResponsiveUtils>();

  final ValueNotifier<List<User>?> _membersNotifier = ValueNotifier(null);

  final ValueNotifier<List<User>?> _displayMembersNotifier = ValueNotifier(
    null,
  );

  StreamSubscription? _powerLevelsSubscription;
  ProviderSubscription<RoomMembersState>? _roomMembersSubscription;

  late List<ChatDetailsPage> tabList;

  bool _hasMeetings = false;

  ProviderSubscription<AsyncValue<List<RoomMeeting>>>? _meetingsSubscription;

  final removeUsersChangeNotifier = SelectedUsersMapChangeNotifier();

  Room? get room;

  ChatDetailsScreenEnum get chatType;

  int get actualMembersCount => room!.summary.actualMembersCount;

  bool get isMobileAndTablet =>
      responsive.isMobile(context) || responsive.isTablet(context);

  SameTypeEventsBuilderController? _mediaListController;
  SameTypeEventsBuilderController? _linksListController;
  SameTypeEventsBuilderController? _filesListController;
  TabController? tabController;

  late final _timelineLoader = SharedTimelineLoader(() => room!.getTimeline());

  StreamSubscription? _onRoomEventChangedSubscription;

  static const _mediaFetchLimit = 20;
  static const _linksFetchLimit = 20;
  static const _filesFetchLimit = 20;
  static const _membersPerPage = 30;
  int _currentMembersCount = _membersPerPage;

  static const _memberPageKey = PageStorageKey('members');
  static const _mediaPageKey = PageStorageKey('media');
  static const _linksPageKey = PageStorageKey('links');
  static const _filesPageKey = PageStorageKey('files');

  Future<Timeline?> _getTimeline() async {
    if (room == null) return null;
    return _timelineLoader.get();
  }

  Future<Uint8List?> _handleDownloadAndPlayVideo(Event event) {
    return handleDownloadVideoEvent(
      event: event,
      playVideoActionByUrl: (url) =>
          playVideoActionByUrl(context, url, event: event),
    );
  }

  void _initTabList() {
    tabList = [
      if (chatType == ChatDetailsScreenEnum.group) ChatDetailsPage.members,
      // A space holds no messages: nothing to show in these.
      if (room?.isSpace != true) ...[
        ChatDetailsPage.media,
        ChatDetailsPage.links,
        ChatDetailsPage.files,
      ],
      if (_hasMeetings) ChatDetailsPage.meetings,
    ];
  }

  void _listenForMeetings() {
    final roomId = room?.id;
    if (roomId == null) return;
    _meetingsSubscription = ref.listenManual(
      roomMeetingsControllerProvider(roomId),
      (_, meetings) {
        final hasMeetings = meetings.value?.isNotEmpty ?? false;
        if (hasMeetings != _hasMeetings) _showMeetingsTab(hasMeetings);
      },
      fireImmediately: true,
    );
  }

  void _showMeetingsTab(bool hasMeetings) {
    final previous = tabController;
    final shown = previous == null ? null : tabList[previous.index];
    setState(() {
      _hasMeetings = hasMeetings;
      _initTabList();
      tabController = TabController(
        length: tabList.length,
        vsync: this,
        initialIndex: max(0, tabList.indexOf(shown ?? tabList.first)),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => previous?.dispose());
  }

  void _listenForRoomMembersChanged() {
    _onRoomEventChangedSubscription = ref
        .read(matrixClientProvider)
        .onEvent
        .stream
        .listen((event) {
          if (event.isMemberChangedEvent && room?.id == event.roomID) {
            _membersNotifier.value = room?.getParticipants().toList()
              ?..sort(
                (small, great) =>
                    great.powerLevel.level.compareTo(small.powerLevel.level),
              );
            // Log only when summary count disagrees with actual participants list.
            final summaryCount = room?.summary.actualMembersCount ?? 0;
            final participantsCount = _membersNotifier.value?.length ?? 0;
            if (summaryCount != participantsCount) {
              Logs().d(
                '${SentryTrackedEvents.wrongMemberCount.message}: '
                '_listenForRoomMembersChanged() mismatch roomId=${room?.id}, '
                'summaryCount=$summaryCount '
                '(joined=${room?.summary.mJoinedMemberCount}, '
                'invited=${room?.summary.mInvitedMemberCount}), '
                'participantsCount=$participantsCount',
              );
            }
          }
        });
  }

  void _requestMoreMembersAction() async {
    final currentMembersCount = _displayMembersNotifier.value?.length ?? 0;
    final members = _membersNotifier.value;
    if (members == null || currentMembersCount >= members.length) return;

    if (_currentMembersCount < members.length) {
      _currentMembersCount += _membersPerPage;
    }

    final endIndex = min(_currentMembersCount, members.length);
    _displayMembersNotifier.value = members.sublist(0, endIndex);
  }

  void _initDisplayMembers() {
    final members = _membersNotifier.value;
    if (members != null && members.isNotEmpty) {
      final endIndex = _currentMembersCount > members.length
          ? members.length
          : _currentMembersCount;
      _displayMembersNotifier.value = members.sublist(0, endIndex);
    } else {
      _displayMembersNotifier.value = [];
    }
  }

  void _openDialogInvite() {
    if (PlatformInfos.isMobile) {
      Navigator.of(context).push(
        TwakeCupertinoPageRoute(
          builder: (_) => InvitationSelection(roomId: room!.id),
        ),
      );
      return;
    }
    showDialog(
      context: context,
      barrierDismissible: false,
      useSafeArea: false,
      useRootNavigator: !PlatformInfos.isMobile,
      builder: (context) {
        return SlotLayout(
          config: <Breakpoint, SlotLayoutConfig>{
            const WidthPlatformBreakpoint(
              begin: ResponsiveUtils.minDesktopWidth,
            ): SlotLayout.from(
              key: ChatKeys.invitationSelectionWebAndDesktop.key,
              builder: (_) => InvitationSelectionWebView(roomId: room!.id),
            ),
            const WidthPlatformBreakpoint(
              end: ResponsiveUtils.minDesktopWidth,
            ): SlotLayout.from(
              key: ChatKeys.invitationSelectionMobileAndTablet.key,
              builder: (_) => InvitationSelection(roomId: room!.id),
            ),
          },
        );
      },
    );
  }

  Future<void> onUpdateMembers() async {
    final members = room!.getParticipants([Membership.join, Membership.invite])
      ..sort(
        (small, great) =>
            great.powerLevel.level.compareTo(small.powerLevel.level),
      );
    // Log only when summary count disagrees with actual filtered participants.
    final summaryCount = room?.summary.actualMembersCount ?? 0;
    if (summaryCount != members.length) {
      Logs().d(
        '${SentryTrackedEvents.wrongMemberCount.message}: '
        'onUpdateMembers() mismatch roomId=${room?.id}, '
        'summaryCount=$summaryCount '
        '(joined=${room?.summary.mJoinedMemberCount}, '
        'invited=${room?.summary.mInvitedMemberCount}), '
        'filteredParticipantsCount=${members.length}',
      );
    }
    _membersNotifier.value = members;
    _displayMembersNotifier.value = members;
  }

  void _initControllers() {
    tabController = TabController(length: tabList.length, vsync: this);
    _mediaListController = SameTypeEventsBuilderController(
      getTimeline: () => _getTimeline(),
      searchFunc: (event) => event.isVideoOrImage,
      limit: _mediaFetchLimit,
    );
    _linksListController = SameTypeEventsBuilderController(
      getTimeline: () => _getTimeline(),
      searchFunc: (event) => event.isContainsLink,
      limit: _linksFetchLimit,
    );
    _filesListController = SameTypeEventsBuilderController(
      getTimeline: () => _getTimeline(),
      searchFunc: (event) => event.isAFile,
      limit: _filesFetchLimit,
    );
  }

  void _initMembers() {
    if (chatType == ChatDetailsScreenEnum.group) {
      _membersNotifier.value = room?.getParticipants().toList()
        ?..sort(
          (small, great) =>
              great.powerLevel.level.compareTo(small.powerLevel.level),
        );
      // Log only when summary count disagrees with actual participants list.
      final summaryCount = room?.summary.actualMembersCount ?? 0;
      final participantsCount = _membersNotifier.value?.length ?? 0;
      if (summaryCount != participantsCount) {
        Logs().d(
          '${SentryTrackedEvents.wrongMemberCount.message}: '
          '_initMembers() mismatch roomId=${room?.id}, '
          'summaryCount=$summaryCount '
          '(joined=${room?.summary.mJoinedMemberCount}, '
          'invited=${room?.summary.mInvitedMemberCount}), '
          'participantsCount=$participantsCount',
        );
      }
      _initDisplayMembers();
    }
  }

  void _listenerInnerController() {
    if (nestedScrollViewState.currentState?.innerController.shouldLoadMore ==
            true &&
        tabController?.index != null) {
      switch (tabList[tabController!.index]) {
        case ChatDetailsPage.media:
          _mediaListController?.loadMore();
          break;
        case ChatDetailsPage.links:
          _linksListController?.loadMore();
          break;
        case ChatDetailsPage.files:
          _filesListController?.loadMore();
          break;
        case ChatDetailsPage.members:
        case ChatDetailsPage.meetings:
        case ChatDetailsPage.downloads:
          break;
      }
    }
  }

  void refreshDataInTabViewInit() {
    _linksListController?.refresh();
    _mediaListController?.refresh();
    _filesListController?.refresh();
  }

  void _disposeControllers() {
    _mediaListController?.dispose();
    _linksListController?.dispose();
    _filesListController?.dispose();
    tabController?.dispose();
  }

  void onTapAddMembers() {
    _openDialogInvite();
  }

  List<ChatDetailsPageModel> sharedPages() => tabList.map((page) {
    if (chatType == ChatDetailsScreenEnum.group &&
        page == ChatDetailsPage.members) {
      return ChatDetailsPageModel(
        page: page,
        child: ChatDetailsMembersPage(
          key: _memberPageKey,
          displayMembersNotifier: _displayMembersNotifier,
          actualMembersCount: actualMembersCount,
          requestMoreMembersAction: _requestMoreMembersAction,
          openDialogInvite: _openDialogInvite,
          isMobileAndTablet: isMobileAndTablet,
          onUpdatedMembers: () async => await onUpdateMembers(),
          selectedUsersMapChangeNotifier: removeUsersChangeNotifier,
          onSelectMember: _onSelectMember,
          onRemoveMember: _handleOnRemoveMember,
          onChangeRole: _handleChangePermission,
          onAddMembers: room?.canInvite == true ? onTapAddMembers : null,
        ),
      );
    }
    switch (page) {
      case ChatDetailsPage.media:
        return ChatDetailsPageModel(
          page: page,
          child: _mediaListController == null
              ? const SizedBox()
              : ChatDetailsMediaPage(
                  key: _mediaPageKey,
                  controller: _mediaListController!,
                  handleDownloadVideoEvent: _handleDownloadAndPlayVideo,
                  // closeRightColumn: widget.closeRightColumn,
                ),
        );
      case ChatDetailsPage.links:
        return ChatDetailsPageModel(
          page: page,
          child: _linksListController == null
              ? const SizedBox()
              : ChatDetailsLinksPage(
                  key: _linksPageKey,
                  controller: _linksListController!,
                ),
        );
      case ChatDetailsPage.files:
        return ChatDetailsPageModel(
          page: page,
          child: _filesListController == null
              ? const SizedBox()
              : ChatDetailsFilesPage(
                  key: _filesPageKey,
                  controller: _filesListController!,
                ),
        );
      case ChatDetailsPage.meetings:
        return ChatDetailsPageModel(
          page: page,
          child: RoomMeetingsPage(roomId: room!.id),
        );
      case ChatDetailsPage.members:
      case ChatDetailsPage.downloads:
        return ChatDetailsPageModel(page: page, child: const SizedBox());
    }
  }).toList();

  void _onSelectMember(User user) {
    if (!PlatformInfos.isMobile) return;

    if (!user.canBan) {
      TwakeSnackBar.show(context, L10n.of(context)!.removeMemberSelectionError);
      return;
    }

    removeUsersChangeNotifier.onUserTileTap(context, user);
  }

  void _handleOnRemoveMember(User user) {
    if (room == null) return;
    unawaited(
      ref
          .read(roomMembersControllerProvider(room!.id).notifier)
          .removeMember(user.id),
    );
  }

  void _handleChangePermission(User user, {DefaultPowerLevelMember? role}) {
    if (room == null) return;

    if (role != null) {
      _setPermission(user, role);
    } else if (PlatformInfos.isDesktop) {
      _openAssignRolesPageForWeb(user);
    } else {
      _openAssignRolesPageForMobile(user);
    }
  }

  void _setPermission(User user, DefaultPowerLevelMember role) {
    unawaited(
      ref
          .read(roomMembersControllerProvider(room!.id).notifier)
          .changeRole(userId: user.id, powerLevel: role.powerLevel),
    );
  }

  void removeSelectedMembers() {
    if (room == null) return;
    final userIds = removeUsersChangeNotifier.usersList
        .map((user) => user.id)
        .toList();
    unawaited(
      ref
          .read(roomMembersControllerProvider(room!.id).notifier)
          .removeMembers(userIds),
    );
  }

  void _onRoomMembersStateChanged(
    RoomMembersState? previous,
    RoomMembersState next,
  ) {
    if (next case RoomMembersBusy(
      :final action,
    ) when action != RoomMembersAction.unban) {
      TwakeDialog.showLoadingDialog(context);
      return;
    }
    if (previous case RoomMembersBusy(
      :final action,
    ) when action != RoomMembersAction.unban) {
      TwakeDialog.hideLoadingDialog(context);
      if (next case RoomMembersFailed(:final error)) {
        _showRoomMembersError(action, error);
      }
      if (action == RoomMembersAction.remove) {
        removeUsersChangeNotifier.unselectAllUsers();
      }
      unawaited(onUpdateMembers());
    }
  }

  void _showRoomMembersError(
    RoomMembersAction action,
    RoomMembersException error,
  ) {
    final l10n = L10n.of(context)!;
    final message = switch (error) {
      RoomMembersFailedException() => l10n.oopsSomethingWentWrong,
      RoomMembersPermissionDeniedException() => switch (action) {
        RoomMembersAction.changeRole => l10n.permissionErrorChangeRole,
        RoomMembersAction.removeMember ||
        RoomMembersAction.remove => l10n.permissionErrorBanUser,
        RoomMembersAction.unban => l10n.permissionErrorUnbanUser,
      },
      RoomMembersNotBannedException(:final userIds) => l10n.membersNotRemoved(
        _selectedMemberNames(userIds),
      ),
    };
    TwakeSnackBar.show(context, message);
  }

  String _selectedMemberNames(List<String> userIds) {
    final selected = {
      for (final user in removeUsersChangeNotifier.usersList) user.id: user,
    };
    return userIds
        .map((id) => selected[id]?.calcDisplayname() ?? id)
        .join(', ');
  }

  /// Opens assign roles role picker page for web platform
  Future<void> _openAssignRolesPageForWeb(User user) async {
    if (room == null) return;
    await showDialog(
      context: context,
      barrierColor: Theme.of(context).colorScheme.scrim.withOpacity(0.2),
      builder: (_) => ScaffoldMessenger(
        child: Builder(
          builder: (messengerContext) {
            return AlertDialog(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(16.0)),
              ),
              contentPadding: const EdgeInsets.all(0),
              content: SizedBox(
                width: min(
                  600,
                  MediaQuery.of(messengerContext).size.width * 0.9,
                ),
                height: min(
                  700,
                  MediaQuery.of(messengerContext).size.height * 0.9,
                ),
                child: AssignRolesRolePicker(
                  room: room!,
                  assignedUsers: [user],
                  isDialog: true,
                  rolePickerType: RolePickerTypeEnum.all,
                  onSuccess: () => Navigator.pop(messengerContext),
                ),
              ),
            );
          },
        ),
      ),
    );
    await onUpdateMembers();
  }

  /// Opens assign roles role picker page for mobile platform
  Future<void> _openAssignRolesPageForMobile(User user) async {
    if (room == null) return;
    await Navigator.of(context).push(
      TwakeCupertinoPageRoute(
        settings: const RouteSettings(name: '/assign_roles_role_picker'),
        builder: (context) {
          return AssignRolesRolePicker(
            room: room!,
            assignedUsers: [user],
            rolePickerType: RolePickerTypeEnum.all,
            onSuccess: () => Navigator.pop(context),
          );
        },
      ),
    );
    await onUpdateMembers();
  }

  @override
  void initState() {
    super.initState();
    _initTabList();
    _initMembers();
    _initControllers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _powerLevelsSubscription = room?.powerLevelsChanged.listen((event) {
        _initMembers();
      });
      nestedScrollViewState.currentState?.innerController.addListener(
        () => _listenerInnerController(),
      );
      refreshDataInTabViewInit();
    });
    _listenForRoomMembersChanged();
    _listenForMeetings();
    if (chatType == ChatDetailsScreenEnum.group && room != null) {
      _roomMembersSubscription = ref.listenManual(
        roomMembersControllerProvider(room!.id),
        _onRoomMembersStateChanged,
      );
    }
  }

  @override
  void dispose() {
    _disposeControllers();
    _timelineLoader.dispose();
    _membersNotifier.dispose();
    _displayMembersNotifier.dispose();
    _onRoomEventChangedSubscription?.cancel();
    nestedScrollViewState.currentState?.innerController.dispose();
    _powerLevelsSubscription?.cancel();
    removeUsersChangeNotifier.dispose();
    _roomMembersSubscription?.close();
    _meetingsSubscription?.close();
    super.dispose();
  }
}
