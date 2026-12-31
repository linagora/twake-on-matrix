import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_zxing/scanner.dart';
import 'package:twake_chat/widgets/qr_code_scanner/qr_code_scanner.dart';

class ZxingQrCodeScanner implements QrCodeScanner {
  const ZxingQrCodeScanner();

  @override
  Widget buildCamera({
    required ValueChanged<Uint8List> onCode,
    required ValueChanged<QrCameraFailure> onFailure,
  }) => _ZxingCamera(onCode: onCode, onFailure: onFailure);
}

class _ZxingCamera extends StatefulWidget {
  final ValueChanged<Uint8List> onCode;
  final ValueChanged<QrCameraFailure> onFailure;

  const _ZxingCamera({required this.onCode, required this.onFailure});

  @override
  State<_ZxingCamera> createState() => _ZxingCameraState();
}

class _ZxingCameraState extends State<_ZxingCamera> {
  final _controller = ScannerController(
    formats: {BarcodeFormat.qrCode},
    scanWindow: const ScanWindow.full(),
  );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_reportFailure);
  }

  @override
  void dispose() {
    _controller.removeListener(_reportFailure);
    _controller.dispose();
    super.dispose();
  }

  void _reportFailure() {
    switch (_controller.value.error) {
      case null:
        break;
      case CameraPermissionException():
        widget.onFailure(QrCameraFailure.permissionDenied);
      case CameraNotFoundException():
      case CameraInUseException():
      case CameraUnsupportedException():
      case CameraFailureException():
        widget.onFailure(QrCameraFailure.unavailable);
    }
  }

  @override
  Widget build(BuildContext context) => BarcodeScanner(
    controller: _controller,
    onDetect: (capture) => widget.onCode(capture.barcode.bytes),
    overlayBuilder: (_, _) => const SizedBox.shrink(),
    errorBuilder: (_, _) => const SizedBox.shrink(),
    placeholderBuilder: (_) => const SizedBox.shrink(),
  );
}
