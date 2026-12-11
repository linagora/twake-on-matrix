import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/room_notifications/exceptions/mobile_notifications_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/room_mobile_notifications/room_mobile_notifications_controller.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class RoomMobileNotificationsSwitch extends ConsumerStatefulWidget {
  const RoomMobileNotificationsSwitch({
    super.key,
    required this.roomId,
    this.padding,
  });

  final String roomId;

  final EdgeInsets? padding;

  @override
  ConsumerState<RoomMobileNotificationsSwitch> createState() =>
      _RoomMobileNotificationsSwitchState();
}

class _RoomMobileNotificationsSwitchState
    extends ConsumerState<RoomMobileNotificationsSwitch> {
  bool _isSaving = false;

  Future<void> _save(bool isEnabled) async {
    setState(() => _isSaving = true);
    try {
      await ref
          .read(
            roomMobileNotificationsControllerProvider(widget.roomId).notifier,
          )
          .setEnabled(isEnabled: isEnabled);
    } on MobileNotificationsException {
      if (!mounted) return;
      TwakeSnackBar.show(context, L10n.of(context)!.oopsSomethingWentWrong);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = ref
        .watch(roomMobileNotificationsControllerProvider(widget.roomId))
        .value;
    return LinagoraSettingItem.selectable(
      title: L10n.of(context)!.mobileNotifications,
      leadingIcon: Icons.phone_android_outlined,
      padding: widget.padding,
      value: isEnabled ?? true,
      enabled: isEnabled != null && !_isSaving,
      onChanged: _save,
    );
  }
}
