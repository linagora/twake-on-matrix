import 'dart:async';

import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/room/update_pinned_events_state.dart';
import 'package:twake_chat/domain/enums/pinned_messages_action_enum.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/usecase/room/update_pinned_messages_interactor.dart';
import 'package:twake_chat/pages/chat/chat_context_menu_actions.dart';
import 'package:twake_chat/pages/chat/chat_horizontal_action_menu.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_messages_screen.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_messages_style.dart';
import 'package:twake_chat/pages/chat/context_item_chat_action.dart';
import 'package:twake_chat/presentation/extensions/event_update_extension.dart';
import 'package:twake_chat/presentation/mixins/delete_event_mixin.dart';
import 'package:twake_chat/presentation/mixins/retry_text_message_mixin.dart';
import 'package:twake_chat/presentation/model/forward/forward_argument.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';
import 'package:twake_chat/utils/extension/basic_event_extension.dart';
import 'package:twake_chat/utils/extension/build_context_extension.dart';
import 'package:twake_chat/utils/extension/value_notifier_extension.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/mixins/popup_context_menu_action_mixin.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_mixin.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_style.dart';
import 'package:twake_chat/widgets/mixins/twake_context_menu_mixin.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class PinnedMessages extends StatefulWidget {
  final List<Event?> pinnedEvents;

  final Timeline? timeline;

  /// Lists only the pins of this thread (its root and replies) when set.
  final String? threadRootId;

  const PinnedMessages({
    super.key,
    required this.pinnedEvents,
    this.timeline,
    this.threadRootId,
  });

  @override
  State<StatefulWidget> createState() => PinnedMessagesController();
}

class PinnedMessagesController extends State<PinnedMessages>
    with
        PopupContextMenuActionMixin,
        PopupMenuWidgetMixin,
        TwakeContextMenuMixin,
        DeleteEventMixin,
        RetryTextMessageMixin {
  ValueNotifier<List<Event?>> eventsNotifier = ValueNotifier([]);

  final ValueNotifier<String?> isHoverNotifier = ValueNotifier(null);

  final ScrollController scrollController = ScrollController();

  final updatePinnedMessagesInteractor = getIt
      .get<UpdatePinnedMessagesInteractor>();

  Room? get room =>
      widget.pinnedEvents.firstOrNull?.room ??
      client.getRoomById(GoRouterState.of(context).pathParameters['roomid']!);

  Client get client => Matrix.of(context).client;

  ValueNotifier<List<Event>> selectedEvents = ValueNotifier([]);

  List<String> get selectedPinnedEventsIds =>
      selectedEvents.value.map((event) => event.eventId).toList();

  final ValueNotifier<bool> openingPopupMenu = ValueNotifier(false);

  StreamSubscription<Either<Failure, Success>>? unpinMessagesStreamSubcription;

  StreamSubscription<Either<Failure, Success>>? unpinAllStreamSubcription;

  StreamSubscription<Either<Failure, Success>>?
  unpinSelectedEventsStreamSubcription;

  StreamSubscription<EventUpdate>? onEventStreamSubscription;

  void unpin(String eventId) {
    if (!mounted) return;
    unpinMessagesStreamSubcription = updatePinnedMessagesInteractor
        .execute(room: room!, eventIds: [eventId])
        .listen((event) {
          event.fold(
            (failure) {
              _showErrorSnackbar(failure, onRetry: () => unpin(eventId));
            },
            (success) {
              if (success is UpdatePinnedEventsSuccess) {
                _updateEventsNotifier(
                  eventsNotifier.value
                      .where((event) => event?.eventId != eventId)
                      .toList(),
                );
                if (eventsNotifier.value.isEmpty) {
                  Navigator.of(context).pop(eventsNotifier.value);
                }
              }
            },
          );
        });
  }

  void unpinAll() {
    if (!mounted) return;
    unpinAllStreamSubcription = updatePinnedMessagesInteractor
        .execute(
          room: room!,
          // In a thread, "unpin all" takes off the pins of that thread only.
          eventIds: widget.threadRootId == null
              ? []
              : eventsNotifier.value.nonNulls.map((e) => e.eventId).toList(),
          action: widget.threadRootId == null
              ? PinnedMessagesActionEnum.unpinAll
              : PinnedMessagesActionEnum.unpin,
        )
        .listen((event) {
          event.fold(
            (failure) {
              _showErrorSnackbar(failure, onRetry: unpinAll);
            },
            (success) {
              if (success is UpdatePinnedEventsSuccess) {
                _updateEventsNotifier([]);
                Navigator.of(context).pop();
              }
            },
          );
        });
  }

  void unpinSelectedEvents() => _unpinEvents(selectedPinnedEventsIds);

  void _unpinEvents(List<String> eventIds) {
    if (!mounted) return;
    unpinSelectedEventsStreamSubcription = updatePinnedMessagesInteractor
        .execute(room: room!, eventIds: eventIds)
        .listen((event) {
          event.fold(
            (failure) {
              _showErrorSnackbar(
                failure,
                onRetry: () => _unpinEvents(eventIds),
              );
            },
            (success) {
              if (success is UpdatePinnedEventsSuccess) {
                _updateEventsNotifier(
                  eventsNotifier.value
                      .where((event) => !eventIds.contains(event?.eventId))
                      .toList(),
                );
                selectedEvents.value = selectedEvents.value
                    .where((event) => !eventIds.contains(event.eventId))
                    .toList();
                if (eventsNotifier.value.isEmpty) {
                  Navigator.of(context).pop();
                }
              }
            },
          );
        });
  }

  void _showErrorSnackbar(Failure failure, {required VoidCallback onRetry}) {
    if (!mounted) return;
    if (failure is UnpinEventsFailure) {
      TwakeSnackBar.showError(
        context,
        L10n.of(context)!.failedToUnpin,
        onRetry: onRetry,
      );
    } else if (failure is UpdatePinnedEventsFailure) {
      TwakeSnackBar.showError(
        context,
        failure.exception.toLocalizedString(context),
        onRetry: onRetry,
      );
    }
  }

  bool isSelected(Event event) =>
      selectedEvents.value.any((e) => e.eventId == event.eventId);

  void closeSelectionMode() {
    selectedEvents.value = [];
  }

  void handleContextMenuActionInMore(BuildContext context) {
    openPopupMenuAction(context, context.getCurrentRelativeRectOfWidget(), [
      PopupMenuItem(
        padding: EdgeInsets.zero,
        child: popupItemByTwakeAppRouter(
          context,
          L10n.of(context)!.unpinAllMessages,
          imagePath: Assets.images.icUnpin.path,
          colorIcon: Theme.of(context).colorScheme.onSurface,
          onCallbackAction: () => unpinAll(),
        ),
      ),
    ]);
  }

  void onSelectMessage(Event event) {
    if (!event.redacted) {
      if (selectedEvents.value.contains(event)) {
        selectedEvents.value = selectedEvents.value
            .where((element) => element != event)
            .toList();
      } else {
        selectedEvents.value = [...selectedEvents.value, event];
      }
    }
  }

  void onLongPressMessage(BuildContext context, Event event) {
    if (event.redacted) return;

    if (PinnedMessagesStyle.responsiveUtils.isMobile(context)) {
      _showMessageBottomSheet(event);
    }
  }

  void _showMessageBottomSheet(Event event) async {
    await showAdaptiveBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: getPinnedMessagesActionsList(event).map((action) {
            return popupItemByTwakeAppRouter(
              context,
              action.getTitle(
                context,
                unpin: event.isPinned,
                isSelected: isSelected(event),
              ),
              iconAction: action.getIconData(unpin: event.isPinned),
              imagePath: action.getImagePath(unpin: event.isPinned),
              colorIcon: action.getIconColor(context, event, action),
              onCallbackAction: () =>
                  _handleClickOnContextMenuItem(action, event),
              styleName: action == ChatContextMenuActions.delete
                  ? PopupMenuWidgetStyle.defaultItemTextStyle(context)?.merge(
                      TextStyle(color: LinagoraSysColors.material().error),
                    )
                  : null,
            );
          }).toList(),
        );
      },
    );
  }

  void _initPinnedEvents() {
    if (widget.pinnedEvents.isNotEmpty) {
      _updateEventsNotifier(widget.pinnedEvents);
    } else {
      final currentRoomId = GoRouterState.of(context).pathParameters['roomid'];
      if (currentRoomId != null) {
        final threadRootId = widget.threadRootId;
        if (threadRootId == null) {
          RoomRoute(roomid: currentRoomId).go(context);
        } else {
          ThreadRoute(roomid: currentRoomId, rootid: threadRootId).go(context);
        }
      }
    }
  }

  void onClickBackButton() {
    Navigator.of(context).pop(
      eventsNotifier.value != widget.pinnedEvents ? eventsNotifier.value : null,
    );
  }

  List<ContextMenuItemChatAction> listHorizontalActionMenuBuilder() {
    final listAction = [ChatHorizontalActionMenu.more];
    return listAction
        .map(
          (action) => ContextMenuItemChatAction(
            action,
            action.getContextMenuItemState(),
          ),
        )
        .toList();
  }

  void onHover(bool isHovered, int index, Event event) {
    if (widget.pinnedEvents.asMap().containsKey(index) &&
        PinnedMessagesStyle.responsiveUtils.isDesktopPlatformWide(context) &&
        !openingPopupMenu.value) {
      isHoverNotifier.value = isHovered ? event.eventId : null;
    }
  }

  void handleHorizontalActionMenu(
    BuildContext context,
    ChatHorizontalActionMenu actions,
    Event event,
    TapDownDetails tapDownDetails,
  ) {
    switch (actions) {
      case ChatHorizontalActionMenu.more:
        handleContextMenuAction(context, event, tapDownDetails);
        break;
      default:
        break;
    }
  }

  void _handleStateContextMenu() {
    openingPopupMenu.toggle();
  }

  List<Widget> pinnedMessagesActionsList(
    BuildContext context,
    List<ChatContextMenuActions> actions,
    Event event,
  ) {
    return actions.map((action) {
      return popupItemByTwakeAppRouter(
        context,
        action.getTitle(
          context,
          unpin: event.isPinned,
          isSelected: isSelected(event),
        ),
        iconAction: action.getIconData(unpin: event.isPinned),
        imagePath: action.getImagePath(unpin: event.isPinned),
        colorIcon: action.getIconColor(context, event, action),
        onCallbackAction: () => _handleClickOnContextMenuItem(action, event),
        styleName: action == ChatContextMenuActions.delete
            ? PopupMenuWidgetStyle.defaultItemTextStyle(
                context,
              )?.merge(TextStyle(color: LinagoraSysColors.material().error))
            : null,
      );
    }).toList();
  }

  List<ChatContextMenuActions> getPinnedMessagesActionsList(Event event) {
    final listAction = [
      ChatContextMenuActions.forward,
      ChatContextMenuActions.copyMessage,
      if (event.room.canPinMessage) ChatContextMenuActions.pinChat,
      ChatContextMenuActions.jumpToMessage,
      ChatContextMenuActions.select,
      if (PlatformInfos.isDesktop && event.hasAttachment)
        ChatContextMenuActions.downloadFile,
      if (event.canDelete) ChatContextMenuActions.delete,
    ];
    return listAction;
  }

  List<ContextMenuAction> pinnedMessagesContextMenuActionsList(
    BuildContext context,
    Event event,
  ) {
    final actionTiles = getPinnedMessagesActionsList(event).map((action) {
      return ContextMenuAction(
        name: action.getTitle(
          context,
          unpin: event.isPinned,
          isSelected: isSelected(event),
        ),
        icon: action.getIconData(unpin: event.isPinned),
        imagePath: action.getImagePath(unpin: event.isPinned),
        colorIcon: action.getIconColor(context, event, action),
        styleName: action == ChatContextMenuActions.delete
            ? PopupMenuWidgetStyle.defaultItemTextStyle(
                context,
              )?.merge(TextStyle(color: LinagoraSysColors.material().error))
            : null,
      );
    }).toList();
    return actionTiles;
  }

  Future<void> _handleClickOnContextMenuItem(
    ChatContextMenuActions action,
    Event event,
  ) async {
    switch (action) {
      case ChatContextMenuActions.select:
        onSelectMessage(event);
        break;
      case ChatContextMenuActions.copyMessage:
        await event.copy(context, widget.timeline!);
        break;
      case ChatContextMenuActions.pinChat:
        unpin(event.eventId);
        break;
      case ChatContextMenuActions.forward:
        forwardEventAction(event);
        break;
      case ChatContextMenuActions.downloadFile:
        await event.saveFile(context);
        break;
      case ChatContextMenuActions.jumpToMessage:
        jumpToMessage(context, event);
        break;
      case ChatContextMenuActions.delete:
        deleteEventAction(context, event);
        break;
      default:
        break;
    }
  }

  void jumpToMessage(BuildContext context, Event event) {
    final roomId = event.roomId;
    if (roomId == null) return;
    context.goToRoomWithEvent(
      roomId,
      event.eventId,
      threadRootId: widget.threadRootId ?? ThreadRules.threadRootOf(event),
    );
  }

  void forwardEventAction(Event event) async {
    final message = event
        .getDisplayEventWithoutEditEvent(widget.timeline!)
        .formatContentForwards();
    ForwardRoute($extra: ForwardArgument(messages: [message])).go(context);
  }

  void handleContextMenuAction(
    BuildContext context,
    Event event,
    TapDownDetails tapDownDetails,
  ) async {
    final offset = tapDownDetails.globalPosition;
    final listActions = pinnedMessagesContextMenuActionsList(context, event);
    _handleStateContextMenu();
    final selectedActionIndex = await showTwakeContextMenu(
      context: context,
      offset: offset,
      listActions: listActions,
      onClose: _handleStateContextMenu,
    );
    if (selectedActionIndex != null && selectedActionIndex is int) {
      _handleClickOnContextMenuItem(
        getPinnedMessagesActionsList(event)[selectedActionIndex],
        event,
      );
    }
  }

  void _listenRoomUpdateEvent() {
    if (room == null) return;
    onEventStreamSubscription = client.onEvent.stream.listen((eventUpdate) {
      Logs().d(
        'PinnedMessages::_listenRoomUpdateEvent():: Event Update Content ${eventUpdate.content}',
      );
      if (eventUpdate.isPinnedEventsHasChanged) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          eventUpdate.updatePinnedMessage(
            onPinnedMessageUpdated:
                ({
                  required bool isInitial,
                  required bool isUnpin,
                  String? eventId,
                }) {
                  _handlePinnedMessageCallBack();
                },
          );
        });
      }
    });
  }

  void _handlePinnedMessageCallBack() async {
    try {
      final threadRootId = widget.threadRootId;
      final result =
          (await Future.wait(room!.pinnedEventIds.map(room!.getEventById)))
              .nonNulls
              .where((e) => threadRootId == null || e.isInThread(threadRootId))
              .toList();

      if (result.isNotEmpty) {
        _updateEventsNotifier(result);
      }

      if (eventsNotifier.value.isNotEmpty && result.isEmpty) {
        _updateEventsNotifier(result);
        Navigator.of(context).pop();
      }
    } on MatrixException catch (exception) {
      Logs().e(
        'PinnedMessages::_handlePinnedMessageCallBack():: ErrorCode ${exception.errcode}: ${exception.errorMessage}',
      );
    }
  }

  void _updateEventsNotifier(List<Event?> events) {
    eventsNotifier.value = events;
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _initPinnedEvents();
      _listenRoomUpdateEvent();
    });
  }

  @override
  void dispose() {
    scrollController.dispose();
    isHoverNotifier.dispose();
    Future.wait([
      unpinAllStreamSubcription?.cancel() ?? Future.value(),
      unpinMessagesStreamSubcription?.cancel() ?? Future.value(),
      unpinSelectedEventsStreamSubcription?.cancel() ?? Future.value(),
      onEventStreamSubscription?.cancel() ?? Future.value(),
    ]).whenComplete(() => eventsNotifier.dispose());
    disposeDeleteEventMixin();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PinnedMessagesScreen(this);
  }
}
