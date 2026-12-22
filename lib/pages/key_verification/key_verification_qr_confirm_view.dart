import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/pages/key_verification/key_verification_sas_style.dart';
import 'package:twake_chat/pages/key_verification/single_action_mixin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class KeyVerificationQrConfirmView extends StatefulWidget {
  final bool isSelfVerification;
  final Future<bool> Function() onConfirm;
  final Future<void> Function() onReject;

  const KeyVerificationQrConfirmView({
    super.key,
    required this.isSelfVerification,
    required this.onConfirm,
    required this.onReject,
  });

  @override
  State<KeyVerificationQrConfirmView> createState() =>
      _KeyVerificationQrConfirmViewState();
}

class _KeyVerificationQrConfirmViewState
    extends State<KeyVerificationQrConfirmView>
    with SingleActionMixin {
  bool _hasFailedToConfirm = false;

  Future<void> _confirm() async {
    setState(() => _hasFailedToConfirm = false);
    final isConfirmed = await widget.onConfirm();
    if (mounted) setState(() => _hasFailedToConfirm = !isConfirmed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          Assets.images.icMascotVerifyDevices.path,
          width: KeyVerificationSasStyle.mascotWidth,
          height: KeyVerificationSasStyle.mascotHeight,
          fit: BoxFit.contain,
        ),
        const SizedBox(height: LinagoraSpacing.base * 2),
        Padding(
          padding: KeyVerificationSasStyle.headingPadding,
          child: Text(
            widget.isSelfVerification
                ? l10n.confirmQrScanTitle
                : l10n.confirmQrScanOtherPersonTitle,
            textAlign: TextAlign.center,
            style: KeyVerificationSasStyle.titleStyle(context),
          ),
        ),
        if (_hasFailedToConfirm) ...[
          const SizedBox(height: LinagoraSpacing.base),
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.confirmQrScanFailed,
              textAlign: TextAlign.center,
              style: KeyVerificationSasStyle.errorStyle(context),
            ),
          ),
        ],
        const SizedBox(height: LinagoraSpacing.base * 2),
        Row(
          children: [
            Expanded(
              child: LinagoraButton(
                label: l10n.no,
                variant: LinagoraButtonVariant.outlined,
                onPressed: guard(widget.onReject),
              ),
            ),
            const SizedBox(width: LinagoraSpacing.base),
            Expanded(
              child: LinagoraButton(
                label: l10n.yes,
                onPressed: guard(_confirm),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
