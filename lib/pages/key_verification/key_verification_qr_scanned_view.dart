import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/key_verification/key_verification_sas_style.dart';

class KeyVerificationQrScannedView extends StatelessWidget {
  final bool isSelfVerification;

  const KeyVerificationQrScannedView({
    super.key,
    required this.isSelfVerification,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.check_circle,
          size: KeyVerificationSasStyle.scannedCheckSize,
          color: TwakeUiColors.of(context).success.main,
        ),
        const SizedBox(height: LinagoraSpacing.base * 2),
        Padding(
          padding: KeyVerificationSasStyle.headingPadding,
          child: Text(
            l10n.codeScannedTitle,
            textAlign: TextAlign.center,
            style: KeyVerificationSasStyle.titleStyle(context),
          ),
        ),
        const SizedBox(height: LinagoraSpacing.base),
        Text(
          isSelfVerification
              ? l10n.codeScannedDescription
              : l10n.codeScannedOtherPersonDescription,
          textAlign: TextAlign.center,
          style: KeyVerificationSasStyle.supportingStyle(context),
        ),
      ],
    );
  }
}
