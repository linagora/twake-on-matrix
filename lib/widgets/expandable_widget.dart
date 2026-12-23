import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class ExpandableWidget extends StatelessWidget {
  final Widget parentWidget;
  final Widget? childWidget;
  final bool isExpanded;
  final void Function()? onTap;
  final EdgeInsets? padding;
  final EdgeInsets? margin;
  final EdgeInsets? dividerPadding;

  const ExpandableWidget({
    super.key,
    required this.parentWidget,
    this.childWidget,
    this.isExpanded = true,
    this.onTap,
    this.padding,
    this.margin,
    this.dividerPadding,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TwakeInkWell(
          onTap: () => onTap?.call(),
          child: Container(
            padding:
                padding ??
                const EdgeInsets.symmetric(vertical: 13.0, horizontal: 16.0),
            margin: margin,
            child: parentWidget,
          ),
        ),
        if (isExpanded) childWidget ?? const SizedBox.shrink(),
        Padding(
          padding: dividerPadding ?? EdgeInsets.zero,
          child: Divider(
            color: LinagoraStateLayer(
              LinagoraSysColors.material().surfaceTint,
            ).opacityLayer3,
            height: 1,
            thickness: 1,
          ),
        ),
      ],
    );
  }
}
