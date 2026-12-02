import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';
import 'package:twake_chat/widgets/offline_banner/offline_banner_style.dart';

/// Shown under a header while the network or the homeserver is lost; it goes
/// away by itself once the sync answers again.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loss = ref.watch(connectionLossProvider).value ?? ConnectionLoss.none;
    final l10n = L10n.of(context)!;
    final message = switch (loss) {
      ConnectionLoss.none => null,
      ConnectionLoss.network => l10n.offlineBannerNoNetwork,
      ConnectionLoss.server => l10n.offlineBannerServerUnreachable,
    };
    return AnimatedSize(
      duration: OfflineBannerStyle.animationDuration,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: OfflineBannerStyle.animationDuration,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: animation.drive(
              Tween(begin: OfflineBannerStyle.slideFrom, end: Offset.zero),
            ),
            child: child,
          ),
        ),
        child: message == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                key: ValueKey(loss),
                padding: OfflineBannerStyle.padding,
                child: LinagoraAlert(
                  message: message,
                  color: LinagoraAlertColor.warning,
                  size: LinagoraAlertSize.compact,
                ),
              ),
      ),
    );
  }
}
