import 'package:flutter/material.dart';
import 'package:pull_down_button/pull_down_button.dart';

class MessagePullDownMenu extends StatelessWidget {
  const MessagePullDownMenu({super.key, required this.items});

  final List<PullDownMenuEntry> items;

  static PullDownMenuItemTheme itemTheme(
    BuildContext context, {
    required bool isDestructive,
  }) => PullDownMenuItemTheme(
    textStyle: Theme.of(context).textTheme.bodyLarge!.copyWith(
      color: isDestructive
          ? Theme.of(context).colorScheme.error
          : Theme.of(context).colorScheme.onSurface,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PullDownMenu(
      routeTheme: PullDownMenuRouteTheme(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: .circular(20),
      ),
      items: items,
    );
  }
}
