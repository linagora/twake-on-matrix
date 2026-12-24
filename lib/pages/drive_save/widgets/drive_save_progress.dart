import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';
import 'package:twake_chat/pages/drive_save/drive_save_controller.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_state.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

enum DriveSaveSpinnerSize {
  overMedia(MessageContentStyle.videoCenterButtonSize),
  leading(40);

  const DriveSaveSpinnerSize(this.diameter);

  final double diameter;
}

class DriveSaveProgress extends StatelessWidget {
  const DriveSaveProgress({
    super.key,
    required this.attachment,
    required this.child,
  }) : size = DriveSaveSpinnerSize.overMedia;

  const DriveSaveProgress.leading({
    super.key,
    required this.attachment,
    required this.child,
  }) : size = DriveSaveSpinnerSize.leading;

  final DriveAttachmentRef? attachment;
  final Widget child;
  final DriveSaveSpinnerSize size;

  @override
  Widget build(BuildContext context) {
    if (attachment == null) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        DriveSaveSpinner(attachment, size: size),
      ],
    );
  }
}

class DriveSaveSpinner extends ConsumerWidget {
  const DriveSaveSpinner(
    this.attachment, {
    super.key,
    this.size = DriveSaveSpinnerSize.overMedia,
  });

  const DriveSaveSpinner.leading(this.attachment, {super.key})
    : size = DriveSaveSpinnerSize.leading;

  static const spinnerKey = ValueKey('drive_save_spinner');

  static const driveIconKey = ValueKey('drive_save_drive_icon');

  final DriveAttachmentRef? attachment;
  final DriveSaveSpinnerSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attachment = this.attachment;
    if (attachment == null) return const SizedBox.shrink();
    final isSaving = ref.watch(
      driveSaveControllerProvider.select(
        (states) => states[attachment] is DriveSaveInProgress,
      ),
    );
    if (!isSaving) return const SizedBox.shrink();
    return Positioned.fill(
      key: spinnerKey,
      child: IgnorePointer(child: _SavingSpinner(size)),
    );
  }
}

class _SavingSpinner extends StatelessWidget {
  const _SavingSpinner(this.size);

  static const double _driveIconSize = 20;

  final DriveSaveSpinnerSize size;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: size.diameter,
      height: size.diameter,
      decoration: const BoxDecoration(
        color: MessageContentStyle.backgroundColorCenterButton,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: TwakeProgressIndicator(
        size: TwakeProgressIndicatorSize.large,
        color: MessageContentStyle.onMediaColor,
        semanticsLabel: L10n.of(context)!.savingToDrive,
        center: Assets.images.icTwakeDrive.svg(
          key: DriveSaveSpinner.driveIconKey,
          width: _driveIconSize,
          height: _driveIconSize,
        ),
      ),
    ),
  );
}
