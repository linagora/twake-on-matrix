import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/search/linagora_search_bar.dart';
import 'package:linagora_design_flutter/search/linagora_search_bar_style.dart';
import 'package:twake_chat/widgets/high_contrast/high_contrast_outline.dart';

/// The [LinagoraSearchBar] of the design system, which has fixed colours: in
/// high contrast it takes those of the theme, and an edge.
class TwakeSearchBar extends StatelessWidget {
  const TwakeSearchBar({
    super.key,
    required this.hintText,
    required this.clearTooltip,
    this.controller,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onClear,
    this.onTap,
    this.trailing,
    this.onTapOutside,
    this.contextMenuBuilder,
  });

  final String hintText;
  final String clearTooltip;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final VoidCallback? onTap;
  final Widget? trailing;
  final TapRegionCallback? onTapOutside;
  final EditableTextContextMenuBuilder? contextMenuBuilder;

  static LinagoraSearchBarStyle _styleOf(BuildContext context) {
    final style = LinagoraSearchBarStyle.of(context);
    if (!MediaQuery.highContrastOf(context)) return style;
    final scheme = Theme.of(context).colorScheme;
    return LinagoraSearchBarStyle(
      height: style.height,
      color: scheme.surface,
      textStyle: style.textStyle,
      textColor: scheme.onSurface,
      hintColor: scheme.onSurfaceVariant,
      iconSize: style.iconSize,
      iconColor: scheme.onSurfaceVariant,
      clearIconSize: style.clearIconSize,
      clearIconColor: scheme.onSurface,
      cursorColor: scheme.primary,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = _styleOf(context);
    return HighContrastOutline(
      side: HighContrastOutline.edgeOf(context),
      borderRadius: BorderRadius.circular(style.height / 2),
      child: LinagoraSearchBar(
        hintText: hintText,
        clearTooltip: clearTooltip,
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        onChanged: onChanged,
        onClear: onClear,
        onTap: onTap,
        trailing: trailing,
        onTapOutside: onTapOutside,
        contextMenuBuilder: contextMenuBuilder,
        style: style,
      ),
    );
  }
}
