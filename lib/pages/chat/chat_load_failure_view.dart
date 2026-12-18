import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ChatLoadFailureView extends StatelessWidget {
  final VoidCallback onRetry;

  // LinagoraEmptyState always lays its illustration out at 140 dp, so below
  // this height the card, the gap and Retry no longer fit.
  static const double _minHeightForIllustration = 560;

  const ChatLoadFailureView({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(LinagoraSpacing.base * 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (constraints.maxHeight >= _minHeightForIllustration)
                LinagoraEmptyState(
                  compact: true,
                  illustration: SvgPicture.asset(
                    Assets.images.icEmptySearch.path,
                  ),
                  title: l10n.chatNeedsConnection,
                )
              else
                Text(
                  l10n.chatNeedsConnection,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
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
      ),
    );
  }
}
