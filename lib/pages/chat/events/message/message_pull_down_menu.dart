import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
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
          ? LinagoraSysColors.material().error
          : LinagoraRefColors.material().neutral[30],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PullDownMenu(
      routeTheme: PullDownMenuRouteTheme(
        backgroundColor: LinagoraRefColors.material().primary[100],
        borderRadius: .circular(20),
      ),
      items: items,
    );
  }
}
