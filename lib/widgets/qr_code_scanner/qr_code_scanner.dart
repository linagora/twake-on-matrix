import 'dart:typed_data';

import 'package:flutter/widgets.dart';

enum QrCameraFailure { permissionDenied, unavailable }

abstract interface class QrCodeScanner {
  Widget buildCamera({
    required ValueChanged<Uint8List> onCode,
    required ValueChanged<QrCameraFailure> onFailure,
  });
}
