import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/events/reply_content.dart';
import 'package:twake_chat/pages/chat/reply_display_style.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ReplyDisplay extends StatelessWidget {
  final ChatController controller;

  const ReplyDisplay(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: controller.replyEventNotifier.value != null
          ? ReplyDisplayStyle.replyDisplayPadding
          : EdgeInsets.zero,
      child: AnimatedContainer(
        duration: TwakeThemes.animationDuration,
        curve: TwakeThemes.animationCurve,
        height: controller.replyEventNotifier.value != null
            ? ReplyDisplayStyle.replyContainerHeight
            : 0,
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(),
        // Laid out at full height while the container grows, then clipped
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: ReplyDisplayStyle.replyContainerHeight,
          maxHeight: ReplyDisplayStyle.replyContainerHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: controller.replyEventNotifier.value != null
                    ? ReplyContent(
                        controller.replyEventNotifier.value!,
                        timeline: controller.timeline!,
                      )
                    : const SizedBox.shrink(),
              ),
              Padding(
                padding: ReplyDisplayStyle.iconClosePadding,
                child: IconButton(
                  tooltip: L10n.of(context)!.close,
                  icon: Icon(
                    Icons.close,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  onPressed: onPressedAction,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void onPressedAction() {
    if (controller.replyEventNotifier.value != null) {
      controller.cancelReplyEventAction();
      return;
    }
  }
}
