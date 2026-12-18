import 'package:flutter/material.dart';

class TwakeChip extends StatelessWidget {
  final String text;

  final EdgeInsets paddingText;

  final Color textColor;

  final Widget? leading;

  /// Shows a remove button at the end when set.
  final VoidCallback? onDeleted;

  final String? deleteTooltip;

  const TwakeChip({
    super.key,
    required this.text,
    this.paddingText = const EdgeInsets.symmetric(
      horizontal: 12.0,
      vertical: 4.0,
    ),
    required this.textColor,
    this.leading,
    this.onDeleted,
    this.deleteTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: textColor),
    );
    final leading = this.leading;
    final onDeleted = this.onDeleted;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.0),
        color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.08),
      ),
      child: leading == null && onDeleted == null
          ? Padding(padding: paddingText, child: label)
          : Padding(
              padding: EdgeInsetsDirectional.only(
                start: leading == null ? paddingText.left : 4,
                end: onDeleted == null ? paddingText.right : 4,
                top: 4,
                bottom: 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading, const SizedBox(width: 6)],
                  label,
                  if (onDeleted != null)
                    InkResponse(
                      onTap: onDeleted,
                      radius: 14,
                      child: Tooltip(
                        message: deleteTooltip ?? '',
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.close, size: 16, color: textColor),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
