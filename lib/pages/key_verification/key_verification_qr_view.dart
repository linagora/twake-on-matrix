import 'dart:typed_data';

import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/key_verification/key_verification_incomplete_message.dart';
import 'package:twake_chat/pages/key_verification/key_verification_qr_scan_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_sas_style.dart';
import 'package:twake_chat/pages/key_verification/single_action_mixin.dart';
import 'package:twake_chat/widgets/qr_code_scanner/qr_code_scanner.dart';
import 'package:twake_chat/widgets/twake_components/twake_qr_code_view.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class KeyVerificationQrView extends StatefulWidget {
  final Uint8List? qrData;
  final bool isSelfVerification;
  final bool comparesEmojis;
  final Future<bool> Function()? onCompareSas;
  final Future<bool> Function(Uint8List code)? onScan;

  const KeyVerificationQrView({
    super.key,
    required this.qrData,
    required this.isSelfVerification,
    required this.comparesEmojis,
    required this.onCompareSas,
    required this.onScan,
  });

  @override
  State<KeyVerificationQrView> createState() => _KeyVerificationQrViewState();
}

class _KeyVerificationQrViewState extends State<KeyVerificationQrView>
    with SingleActionMixin {
  bool _isIncomplete = false;
  bool _isScanning = false;
  bool _isVerifying = false;
  QrCameraFailure? _cameraFailure;

  void _startScanning() => setState(() {
    _isScanning = true;
    _isIncomplete = false;
    _cameraFailure = null;
  });

  void _stopScanning([QrCameraFailure? failure]) => setState(() {
    _isScanning = false;
    _cameraFailure = failure;
  });

  Future<void> _compare(Future<bool> Function() onCompareSas) async {
    setState(() => _isIncomplete = false);
    final hasStarted = await onCompareSas();
    if (mounted) setState(() => _isIncomplete = !hasStarted);
  }

  Future<void> _verify(
    Future<bool> Function(Uint8List code) onScan,
    Uint8List code,
  ) async {
    _isVerifying = true;
    final hasReachedServer = await onScan(code);
    _isVerifying = false;
    if (!mounted || hasReachedServer) return;
    _stopScanning();
    setState(() => _isIncomplete = true);
  }

  String _description(L10n l10n) {
    if (widget.qrData != null) {
      return widget.isSelfVerification
          ? l10n.scanThisCodeDescription
          : l10n.scanThisCodeOtherPersonDescription;
    }
    if (widget.onScan == null) return l10n.qrCodeUnavailable;
    return widget.isSelfVerification
        ? l10n.scanOtherDeviceCodeDescription
        : l10n.scanOtherPersonCodeDescription;
  }

  @override
  Widget build(BuildContext context) {
    final onScan = widget.onScan;
    return PopScope(
      canPop: !_isScanning,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isVerifying) _stopScanning();
      },
      child: _isScanning && onScan != null
          ? KeyVerificationQrScanView(
              isSelfVerification: widget.isSelfVerification,
              onVerificationCode: (code) => _verify(onScan, code),
              onCameraFailure: _stopScanning,
              onBack: _stopScanning,
            )
          : _buildMethods(context),
    );
  }

  Widget _buildMethods(BuildContext context) {
    final l10n = L10n.of(context)!;
    final qrData = widget.qrData;
    final onCompareSas = widget.onCompareSas;
    final cameraFailure = _cameraFailure;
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
        if (_isIncomplete) ...[
          const SizedBox(height: LinagoraSpacing.base),
          const KeyVerificationIncompleteMessage(),
        ],
        if (cameraFailure != null) ...[
          const SizedBox(height: LinagoraSpacing.base),
          Semantics(
            liveRegion: true,
            child: Text(
              switch (cameraFailure) {
                QrCameraFailure.permissionDenied => l10n.cameraAccessDenied,
                QrCameraFailure.unavailable => l10n.cameraUnavailable,
              },
              textAlign: TextAlign.center,
              style: KeyVerificationSasStyle.errorStyle(context),
            ),
          ),
        ],
        if (widget.onScan != null) ...[
          const SizedBox(height: LinagoraSpacing.base * 2),
          LinagoraButton(
            label: l10n.scanOtherDeviceCode,
            variant: LinagoraButtonVariant.outlined,
            onPressed: _startScanning,
          ),
        ],
        if (onCompareSas != null) ...[
          const SizedBox(height: LinagoraSpacing.base * 2),
          LinagoraButton(
            label: widget.comparesEmojis
                ? l10n.compareEmojisInstead
                : l10n.compareNumbersInstead,
            variant: LinagoraButtonVariant.text,
            onPressed: guard(() => _compare(onCompareSas)),
          ),
        ],
      ],
    );
  }
}
