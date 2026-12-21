import 'dart:async';
import 'dart:typed_data';

import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/enum/key_verification/key_verification_code_enum.dart';

extension KeyVerificationExtension on KeyVerification {
  static const requestLifetime = Duration(minutes: 10);

  Timer startLocalTimeout() => Timer(requestLifetime, () {
    if (!isDone) cancel(KeyVerificationCodeEnum.timeout.code);
  });

  bool get canShowQrCode => possibleMethods.contains(EventTypes.QRShow);

  bool get canCompareSas => possibleMethods.contains(EventTypes.Sas);

  bool get appSupportsEmojis =>
      client.verificationMethods.contains(KeyVerificationMethod.emoji);

  Uint8List? get qrCodeBytes {
    final qrCode = this.qrCode;
    return qrCode == null ? null : Uint8List.fromList(qrCode.qrDataRawBytes);
  }
}
