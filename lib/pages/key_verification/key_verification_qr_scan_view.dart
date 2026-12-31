import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/key_verification/key_verification_sas_style.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/key_verification_extension.dart';
import 'package:twake_chat/widgets/qr_code_scanner/zxing_qr_code_scanner.provider.dart';
import 'package:twake_chat/widgets/qr_code_scanner/qr_code_scanner.dart';

class KeyVerificationQrScanView extends ConsumerStatefulWidget {
  final bool isSelfVerification;
  final ValueChanged<Uint8List> onVerificationCode;
  final ValueChanged<QrCameraFailure> onCameraFailure;
  final VoidCallback onBack;

  const KeyVerificationQrScanView({
    super.key,
    required this.isSelfVerification,
    required this.onVerificationCode,
    required this.onCameraFailure,
    required this.onBack,
  });

  @override
  ConsumerState<KeyVerificationQrScanView> createState() =>
      _KeyVerificationQrScanViewState();
}

class _KeyVerificationQrScanViewState
    extends ConsumerState<KeyVerificationQrScanView> {
  bool _isVerifying = false;
  bool _sawUnrelatedCode = false;

  void _onCode(Uint8List code) {
    if (_isVerifying) return;
    if (!code.isVerificationCode) {
      setState(() => _sawUnrelatedCode = true);
      return;
    }
    setState(() => _isVerifying = true);
    widget.onVerificationCode(code);
  }

  String _instruction(L10n l10n) =>
      switch ((_sawUnrelatedCode, widget.isSelfVerification)) {
        (true, true) => l10n.unrelatedQrCode,
        (true, false) => l10n.unrelatedOtherPersonQrCode,
        (false, true) => l10n.scanOtherDeviceCodeDescription,
        (false, false) => l10n.scanOtherPersonCodeDescription,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: KeyVerificationSasStyle.headingPadding,
          child: Text(
            l10n.scanOtherDeviceCode,
            textAlign: TextAlign.center,
            style: KeyVerificationSasStyle.titleStyle(context),
          ),
        ),
        ClipRRect(
          borderRadius: KeyVerificationSasStyle.cameraRadius,
          child: SizedBox.square(
            dimension: KeyVerificationSasStyle.cameraSize,
            child: _isVerifying
                ? const Center(child: CircularProgressIndicator.adaptive())
                : ref
                      .watch(qrCodeScannerProvider)
                      .buildCamera(
                        onCode: _onCode,
                        onFailure: widget.onCameraFailure,
                      ),
          ),
        ),
        const SizedBox(height: LinagoraSpacing.base),
        Semantics(
          liveRegion: _sawUnrelatedCode,
          child: Text(
            _instruction(l10n),
            textAlign: TextAlign.center,
            style: _sawUnrelatedCode
                ? KeyVerificationSasStyle.errorStyle(context)
                : KeyVerificationSasStyle.supportingStyle(context),
          ),
        ),
        const SizedBox(height: LinagoraSpacing.base * 2),
        LinagoraButton(
          label: l10n.back,
          variant: LinagoraButtonVariant.text,
          onPressed: _isVerifying ? null : widget.onBack,
        ),
      ],
    );
  }
}
