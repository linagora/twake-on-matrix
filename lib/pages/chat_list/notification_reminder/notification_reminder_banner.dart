import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/notification_reminder/notification_reminder_controller.dart';

class NotificationReminderBanner extends ConsumerStatefulWidget {
  const NotificationReminderBanner({super.key});

  @override
  ConsumerState<NotificationReminderBanner> createState() =>
      _NotificationReminderBannerState();
}

class _NotificationReminderBannerState
    extends ConsumerState<NotificationReminderBanner> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    // The permission changes outside the app: in its system dialog or settings.
    _lifecycleListener = AppLifecycleListener(
      onResume: () =>
          ref.read(notificationReminderControllerProvider.notifier).refresh(),
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible =
        ref.watch(notificationReminderControllerProvider).value ?? false;
    if (!visible) return const SizedBox.shrink();
    final controller = ref.read(
      notificationReminderControllerProvider.notifier,
    );
    final l10n = L10n.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final textStyle = LinagoraTextStyle.material();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.notifications_off_outlined,
                size: 24,
                color: colors.onPrimaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.notificationsAreOff,
                      style: textStyle.titleSmall.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.turnOnNotificationsToNotMissMessages,
                      style: textStyle.bodyMedium.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: controller.dismiss,
                child: Text(
                  l10n.notNow,
                  style: textStyle.labelLarge.copyWith(color: colors.primary),
                ),
              ),
              FilledButton(
                onPressed: controller.turnOn,
                child: Text(
                  l10n.turnOn,
                  style: textStyle.labelLarge.copyWith(color: colors.onPrimary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
