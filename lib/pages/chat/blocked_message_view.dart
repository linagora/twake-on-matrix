import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';

class BlockedMessageView extends StatelessWidget {
  const BlockedMessageView({super.key});

  @override
  Widget build(BuildContext context) {
    final isMobileResponsive = getIt.get<ResponsiveUtils>().isMobile(context);
    final isTabletLargeResponsive = getIt.get<ResponsiveUtils>().isTabletLarge(
      context,
    );
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isMobileResponsive ? 33.5 : 25,
          vertical: isTabletLargeResponsive ? 17.5 : 12,
        ),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: BoxBorder.fromLTRB(
            top: BorderSide(width: 1, color: colorScheme.outlineVariant),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Icon(
                Icons.front_hand_outlined,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 11.5,
                vertical: 6,
              ),
              child: Text(
                L10n.of(context)!.unblockUserToSendMessages,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontSize: 17,
                  height: 24 / 17,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
