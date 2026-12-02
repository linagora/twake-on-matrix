import 'package:flutter/material.dart';
import 'package:twake_chat/pages/chat/chat.dart';

/// [child] only while the [PinnedEventsView] of [controller] shows.
class WhilePinnedBarShows extends StatelessWidget {
  const WhilePinnedBarShows({
    super.key,
    required this.controller,
    required this.child,
  });

  final ChatController controller;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pinnedEventsController = controller.pinnedEventsController;
    return ValueListenableBuilder(
      valueListenable: pinnedEventsController.getPinnedMessageNotifier,
      builder: (_, _, _) =>
          controller.room!.pinnedEventIds.isNotEmpty &&
              pinnedEventsController.hasPins
          ? child
          : const SizedBox.shrink(),
    );
  }
}
