import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ChatLoadFailureView extends StatelessWidget {
  final bool hasCachedEvents;
  final VoidCallback onRetry;

  const ChatLoadFailureView({
    super.key,
    required this.hasCachedEvents,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LinagoraSpacing.base * 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinagoraEmptyState(
              compact: true,
              illustration: SvgPicture.asset(Assets.images.icEmptySearch.path),
              title: hasCachedEvents
                  ? l10n.chatLoadingTooLong
                  : l10n.chatNeedsConnection,
            ),
            const SizedBox(height: LinagoraSpacing.base * 2),
            LinagoraButton(
              onPressed: onRetry,
              icon: Icons.refresh,
              label: l10n.retry,
            ),
          ],
        ),
      ),
    );
  }
}
