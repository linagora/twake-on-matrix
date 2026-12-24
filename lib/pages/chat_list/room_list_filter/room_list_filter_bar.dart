import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/spaces/folders.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/room_list_filter/room_list_filter_item.dart';
import 'package:twake_chat/pages/chat_list/room_list_filter/room_list_filter_style.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills_style.dart';

/// « All », then the folders: what the room list shows.
class RoomListFilterBar extends ConsumerStatefulWidget {
  const RoomListFilterBar({super.key, this.enabled = true});

  /// False while rows are selected: the view must not change under them.
  final bool enabled;

  @override
  ConsumerState<RoomListFilterBar> createState() => _RoomListFilterBarState();
}

class _RoomListFilterBarState extends ConsumerState<RoomListFilterBar> {
  final _scrollController = ScrollController();
  bool _overflows = false;
  bool _canScrollBack = false;
  bool _canScrollForward = false;
  bool _arrowsUpdatePending = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    _scrollController.animateTo(
      (position.pixels + delta).clamp(0, position.maxScrollExtent),
      duration: RoomListFilterStyle.scrollDuration,
      curve: Curves.easeOut,
    );
  }

  bool _onScroll(Notification notification) {
    if (notification is! ScrollMetricsNotification &&
        notification is! ScrollNotification) {
      return false;
    }
    if (_arrowsUpdatePending) return false;
    _arrowsUpdatePending = true;
    // The notification may come from layout: read the position once it ends.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _updateArrows())
      ..ensureVisualUpdate();
    return false;
  }

  void _updateArrows() {
    _arrowsUpdatePending = false;
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final overflows = position.maxScrollExtent > position.minScrollExtent;
    final canScrollBack = position.pixels > position.minScrollExtent;
    final canScrollForward = position.pixels < position.maxScrollExtent;
    if (overflows == _overflows &&
        canScrollBack == _canScrollBack &&
        canScrollForward == _canScrollForward) {
      return;
    }
    setState(() {
      _overflows = overflows;
      _canScrollBack = canScrollBack;
      _canScrollForward = canScrollForward;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final items = ref.watchRoomListFilterItems(l10n, enabled: widget.enabled);
    return SizedBox(
      height: FilterPillsStyle.heightOf(context),
      child: Row(
        children: [
          if (_overflows)
            _ScrollArrow(
              icon: Icons.chevron_left,
              tooltip: l10n.previous,
              visible: _canScrollBack,
              onPressed: () => _scrollBy(-RoomListFilterStyle.scrollStep),
            ),
          Expanded(
            key: const ValueKey('room_list_filter_chips'),
            child: Semantics(
              label: l10n.roomListFilters,
              child: NotificationListener<Notification>(
                onNotification: _onScroll,
                child: LayoutBuilder(
                  builder: (context, constraints) => ListView(
                    controller: _scrollController,
                    padding: RoomListFilterStyle.listPadding,
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final item in items)
                        _FolderPill(
                          label: item.label,
                          color: item.color,
                          isSelected: item.isSelected,
                          onSelected: item.onSelected,
                          onMenu: item.onMenu,
                          maxWidth: max(
                            0,
                            constraints.maxWidth -
                                RoomListFilterStyle.listPadding.horizontal -
                                RoomListFilterStyle.chipMargin.horizontal,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_overflows)
            _ScrollArrow(
              icon: Icons.chevron_right,
              tooltip: l10n.next,
              visible: _canScrollForward,
              onPressed: () => _scrollBy(RoomListFilterStyle.scrollStep),
            ),
        ],
      ),
    );
  }
}

class _ScrollArrow extends StatelessWidget {
  const _ScrollArrow({
    required this.icon,
    required this.tooltip,
    required this.visible,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool visible;
  final VoidCallback onPressed;

  // A hidden arrow keeps its place: the chips must not shift under the finger.
  @override
  Widget build(BuildContext context) => Visibility(
    visible: visible,
    maintainState: true,
    maintainAnimation: true,
    maintainSize: true,
    child: LinagoraIconButton(
      icon: icon,
      iconSize: RoomListFilterStyle.arrowSize,
      padding: EdgeInsets.zero,
      tooltip: tooltip,
      onPressed: onPressed,
    ),
  );
}

/// The pill of the phone, with the menu button of the selected folder: a mouse
/// has no long press.
class _FolderPill extends StatefulWidget {
  const _FolderPill({
    required this.label,
    required this.isSelected,
    required this.onSelected,
    required this.maxWidth,
    this.color,
    this.onMenu,
  });

  final String label;
  final bool isSelected;

  /// Null disables the chip.
  final VoidCallback? onSelected;
  final double maxWidth;
  final FolderColor? color;
  final void Function(BuildContext context, Offset position)? onMenu;

  @override
  State<_FolderPill> createState() => _FolderPillState();
}

class _FolderPillState extends State<_FolderPill> {
  @override
  void didUpdateWidget(_FolderPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected && !oldWidget.isSelected) _scrollIntoView();
  }

  // The chip and its menu button, once laid out: the arrows they may bring in
  // narrow the row one frame later.
  void _scrollIntoView() {
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      binding.addPostFrameCallback((_) {
        if (!mounted) return;
        // A chip already in view stays where it is.
        for (final policy in const [
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ]) {
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: policy,
            duration: RoomListFilterStyle.scrollDuration,
            curve: Curves.easeOut,
          );
        }
      });
      binding.scheduleFrame();
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final onMenu = widget.onMenu;
    return Padding(
      padding: RoomListFilterStyle.chipMargin,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.maxWidth),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: FilterPill(
                  label: widget.label,
                  dotColor: color == null ? null : Color(color.argb),
                  isSelected: widget.isSelected,
                  onTap: widget.onSelected,
                  onMenu: onMenu,
                ),
              ),
              if (widget.isSelected && onMenu != null)
                Builder(
                  builder: (context) => LinagoraIconButton(
                    key: const ValueKey('room_list_filter_menu'),
                    icon: Icons.more_vert,
                    iconSize: RoomListFilterStyle.menuIconSize,
                    padding: EdgeInsets.zero,
                    tooltip: L10n.of(context)!.more,
                    onPressed: () {
                      final box = context.findRenderObject()! as RenderBox;
                      onMenu(
                        context,
                        box.localToGlobal(box.size.center(Offset.zero)),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
