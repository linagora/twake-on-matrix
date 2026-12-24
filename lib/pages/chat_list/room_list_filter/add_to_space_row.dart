import 'package:twake_chat/config/themes.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/pages/chat_list/chat_list_row_divider.dart';
import 'package:twake_chat/widgets/mixins/popup_menu_widget_style.dart';

/// The last line of an open space: a dashed « + » where the avatars are, and
/// what it adds. A press opens a menu: a new room or a new sub-space.
class AddToSpaceRow extends StatelessWidget {
  const AddToSpaceRow({
    super.key,
    required this.depth,
    required this.onAddRoom,
    required this.onAddSubspace,
  });

  final int depth;
  final VoidCallback onAddRoom;
  final VoidCallback onAddSubspace;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final primary = Theme.of(context).colorScheme.primary;
    final itemStyle = PopupMenuWidgetStyle.defaultItemTextStyle(context);
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.group),
          onPressed: onAddRoom,
          child: Text(l10n.newGroupChat, style: itemStyle),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.view_in_ar),
          onPressed: onAddSubspace,
          child: Text(l10n.newSpace, style: itemStyle),
        ),
      ],
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          PopupMenuWidgetStyle.defaultMenuColor(context),
        ),
      ),
      builder: (context, menu, _) => Padding(
        padding: ChatListItemStyle.padding,
        child: TwakeInkWell(
          isSelected: false,
          onTap: menu.open,
          child: Container(
            height: ChatListItemStyle.spaceItemHeight,
            padding: ChatListItemStyle.paddingBody.add(
              EdgeInsetsDirectional.only(
                start: depth * ChatListItemStyle.depthIndent,
              ),
            ),
            child: Row(
              children: [
                Padding(
                  padding: ChatListItemStyle.paddingAvatar,
                  child: CustomPaint(
                    painter: _DashedCirclePainter(primary),
                    child: SizedBox.square(
                      dimension: ChatListItemStyle.childAvatarSize,
                      child: Icon(Icons.add, color: primary),
                    ),
                  ),
                ),
                Expanded(
                  child: ChatListRowDivider(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.spaceAddRoom,
                        overflow: TextOverflow.ellipsis,
                        style: TwakeThemes.listItemTitleStyle(
                          context,
                        ).copyWith(color: primary),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedCirclePainter extends CustomPainter {
  const _DashedCirclePainter(this.color);

  static const _dashes = 16;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final rect = (Offset.zero & size).deflate(paint.strokeWidth / 2);
    const step = 2 * math.pi / _dashes;
    for (var i = 0; i < _dashes; i++) {
      canvas.drawArc(rect, i * step, step / 2, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedCirclePainter oldDelegate) =>
      oldDelegate.color != color;
}
