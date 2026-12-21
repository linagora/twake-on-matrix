import 'dart:typed_data';

import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/key_verification/key_verification_sas_style.dart';
import 'package:twake_chat/pages/key_verification/single_action_mixin.dart';
import 'package:twake_chat/widgets/twake_components/twake_qr_code_view.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class KeyVerificationQrView extends StatefulWidget {
  final Uint8List? qrData;
  final bool isSelfVerification;
  final bool comparesEmojis;
  final Future<void> Function()? onCompareSas;

  const KeyVerificationQrView({
    super.key,
    required this.qrData,
    required this.isSelfVerification,
    required this.comparesEmojis,
    required this.onCompareSas,
  });

  @override
  State<KeyVerificationQrView> createState() => _KeyVerificationQrViewState();
}

class _KeyVerificationQrViewState extends State<KeyVerificationQrView>
    with SingleActionMixin {
  String _description(L10n l10n) {
    if (widget.qrData == null) return l10n.qrCodeUnavailable;
    return widget.isSelfVerification
        ? l10n.scanThisCodeDescription
        : l10n.scanThisCodeOtherPersonDescription;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final qrData = widget.qrData;
    final onCompareSas = widget.onCompareSas;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (qrData != null) ...[
          Padding(
            padding: KeyVerificationSasStyle.headingPadding,
            child: Text(
              l10n.scanThisCode,
              textAlign: TextAlign.center,
              style: KeyVerificationSasStyle.titleStyle(context),
            ),
          ),
          Semantics(
            image: true,
            label: l10n.scanThisCode,
            child: TwakeQrCodeView.bytes(
              bytes: qrData,
              size: KeyVerificationSasStyle.qrCodeSize,
            ),
          ),
          const SizedBox(height: LinagoraSpacing.base),
        ],
        Text(
          _description(l10n),
          textAlign: TextAlign.center,
          style: KeyVerificationSasStyle.supportingStyle(context),
        ),
        if (onCompareSas != null) ...[
          const SizedBox(height: LinagoraSpacing.base * 2),
          LinagoraButton(
            label: widget.comparesEmojis
                ? l10n.compareEmojisInstead
                : l10n.compareNumbersInstead,
            variant: LinagoraButtonVariant.text,
            onPressed: guard(onCompareSas),
          ),
        ],
      ],
    );
  }
}
