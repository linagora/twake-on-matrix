// reference to: https://pub.dev/packages/contextmenu
import 'dart:math';

import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action_item_widget.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_position.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_style.dart';
import 'package:twake_chat/widgets/mixins/twake_context_menu_style.dart';
import 'package:flutter/material.dart';
import 'package:after_layout/after_layout.dart';
import 'twake_context_menu_area.dart';

const double _kMinTileHeight = 24;

/// The actual [TwakeContextMenu] to be displayed
///
/// You will most likely use [showTwakeContextMenu] to manually display a [TwakeContextMenu].
///
/// If you just want to use a normal [TwakeContextMenu], please use [TwakeContextMenuArea].

class TwakeContextMenu extends StatefulWidget {
  /// The [BuildContext] of the dialog/modal that will display the [TwakeContextMenu]. This is used to close the dialog/modal when the [TwakeContextMenu] is closed.
  final BuildContext dialogContext;

  /// The list of items to be displayed in the [TwakeContextMenu]. This is used to build the UI of items
  final List<ContextMenuAction> listActions;

  /// The [Offset] from coordinate origin the [TwakeContextMenu] will be displayed at.
  final Offset position;

  /// The padding value at the top an bottom between the edge of the [TwakeContextMenu] and the first / last item
  final double? verticalPadding;

  final bool leadingIcon;
  final bool respectLeftPosition;

  const TwakeContextMenu({
    super.key,
    required this.dialogContext,
    required this.listActions,
    required this.position,
    this.verticalPadding,
    this.leadingIcon = false,
    this.respectLeftPosition = false,
  });

  @override
  TwakeContextMenuState createState() => TwakeContextMenuState();
}

class TwakeContextMenuState extends State<TwakeContextMenu>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _animation;

  @override
  void initState() {
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      _animationController.forward();
      final width = _menuKey.currentContext?.size?.width;
      if (mounted && width != null) setState(() => _menuWidth = width);
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  final Map<ValueKey, double> _heights = {};
  final GlobalKey _menuKey = GlobalKey();
  double? _menuWidth;

  // The Stack of the menu, in global coordinates: showDialog wraps it in a
  // SafeArea of the navigator, which may not start at the top of the screen
  // (a call band sits above it).
  Rect get _area {
    final navigator = Navigator.of(widget.dialogContext).context;
    final box = navigator.findRenderObject()! as RenderBox;
    final padding = MediaQuery.paddingOf(navigator);
    return padding.deflateRect(box.localToGlobal(Offset.zero) & box.size);
  }

  double get _stackWidth => _area.width;

  double get _maxMenuWidth => min(
    TwakeContextMenuStyle.menuMaxWidth,
    _stackWidth - 2 * TwakeContextMenuStyle.menuScreenMargin,
  );

  @override
  Widget build(BuildContext context) {
    final contextMenuPosition = _calculatePosition(widget.listActions);
    final items = widget.listActions
        .map(
          (action) => _GrowingWidget(
            child: action,
            closeMenuAction: () {
              closeContextMenu(popResult: widget.listActions.indexOf(action));
            },
            onHeightChange: (height) {
              setState(() {
                _heights[ValueKey(action)] = height;
              });
            },
            leadingIcon: widget.leadingIcon,
          ),
        )
        .toList();
    return GestureDetector(
      onTap: () => closeContextMenu(),
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          height: double.infinity,
          width: double.infinity,
          color: Colors.transparent,
          child: Stack(
            children: [
              Positioned(
                left: contextMenuPosition.left,
                top: contextMenuPosition.top,
                bottom: !PlatformInfos.isMobile
                    ? contextMenuPosition.bottom
                    : null,
                right: contextMenuPosition.right,
                child: ScaleTransition(
                  scale: _animation,
                  alignment: contextMenuPosition.alignment,
                  child: FadeTransition(
                    opacity: _animation,
                    child: Card(
                      key: _menuKey,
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
                          color: TwakeContextMenuStyle.defaultMenuColor(
                            context,
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: min(
                                TwakeContextMenuStyle.menuMinWidth,
                                _maxMenuWidth,
                              ),
                              maxWidth: _maxMenuWidth,
                            ),
                            child: IntrinsicWidth(
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical:
                                      widget.verticalPadding ??
                                      TwakeContextMenuStyle
                                          .defaultVerticalPadding,
                                ),
                                child: ScrollConfiguration(
                                  behavior: ScrollConfiguration.of(
                                    context,
                                  ).copyWith(scrollbars: false),
                                  child: SingleChildScrollView(
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    primary: false,
                                    clipBehavior: Clip.none,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (final item in items) ...[
                                          item,
                                          if (item != items.last)
                                            Divider(
                                              height: PopupMenuWidgetStyle
                                                  .dividerHeight,
                                              thickness: PopupMenuWidgetStyle
                                                  .dividerThickness,
                                              color:
                                                  PopupMenuWidgetStyle.defaultDividerColor(
                                                    context,
                                                  ),
                                            ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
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
      ),
    );
  }

  void closeContextMenu({dynamic popResult}) {
    _animationController.reverse().whenComplete(() {
      Navigator.of(widget.dialogContext).pop<dynamic>(popResult);
    });
  }

  ContextMenuPosition _calculatePosition(List<ContextMenuAction> children) {
    double height =
        2 *
        (widget.verticalPadding ??
            TwakeContextMenuStyle.defaultVerticalPadding);
    for (final element in _heights.values) {
      height += element;
    }

    final heightsNotAvailable = children.length - _heights.length;
    height += heightsNotAvailable * _kMinTileHeight;
    height += max(0, children.length - 1) * PopupMenuWidgetStyle.dividerHeight;

    final area = _area;
    if (height > area.height) height = area.height;

    double positionTop = widget.position.dy - area.top;
    double positionBottom = area.height - positionTop - height;

    if (positionBottom < 0) {
      positionTop += positionBottom;
      positionBottom = 0;
    }

    final double positionLeftTap = widget.position.dx - area.left;
    final double screenWidth = area.width;
    final double availableRightSpace = screenWidth - positionLeftTap;
    double? positionLeft;
    double? positionRight;
    Alignment alignment = Alignment.topLeft;

    const margin = TwakeContextMenuStyle.menuScreenMargin;
    final menuWidth = _menuWidth ?? _maxMenuWidth;
    final maxOffset = max(margin, screenWidth - menuWidth - margin);

    if (availableRightSpace < menuWidth + margin &&
        !widget.respectLeftPosition) {
      positionRight = (screenWidth - positionLeftTap).clamp(margin, maxOffset);
      alignment = Alignment.topRight;
    } else {
      positionLeft = positionLeftTap.clamp(margin, maxOffset);
    }

    return ContextMenuPosition(
      alignment: alignment,
      left: positionLeft,
      top: positionTop,
      right: positionRight,
      bottom: positionBottom,
    );
  }
}

class _GrowingWidget extends StatefulWidget {
  final ContextMenuAction child;
  final ValueChanged<double> onHeightChange;
  final void Function()? closeMenuAction;
  final bool leadingIcon;

  const _GrowingWidget({
    required this.child,
    required this.onHeightChange,
    this.closeMenuAction,
    this.leadingIcon = false,
  });

  @override
  __GrowingWidgetState createState() => __GrowingWidgetState();
}

class __GrowingWidgetState extends State<_GrowingWidget> with AfterLayoutMixin {
  final GlobalKey _key = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: _key,
      child: ContextMenuActionItemWidget(
        action: widget.child,
        closeMenuAction: widget.closeMenuAction,
        leadingIcon: widget.leadingIcon,
      ),
    );
  }

  @override
  void afterFirstLayout(BuildContext context) {
    final newHeight = _key.currentContext!.size!.height;
    widget.onHeightChange.call(newHeight);
  }
}
