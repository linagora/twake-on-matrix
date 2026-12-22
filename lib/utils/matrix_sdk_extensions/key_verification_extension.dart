import 'dart:async';
import 'dart:typed_data';

import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/enum/key_verification/key_verification_code_enum.dart';

extension KeyVerificationExtension on KeyVerification {
  static const requestLifetime = Duration(minutes: 10);

  Timer startLocalTimeout() => Timer(requestLifetime, () {
    if (!isDone) cancelEvenOffline(KeyVerificationCodeEnum.timeout);
  });

  Future<void> cancelEvenOffline(KeyVerificationCodeEnum reason) async {
    try {
      await cancel(reason.code);
    } catch (error, stackTrace) {
      Logs().w('Verification cancel not sent', error, stackTrace);
      if (!isDone) await cancel(reason.code, true);
    }
  }

  bool get hasMadeQrCode => qrCode != null;

  void refuseScanWithoutQrCode() {
    if (state == KeyVerificationState.confirmQRScan && !hasMadeQrCode) {
      cancelEvenOffline(KeyVerificationCodeEnum.unexpectedMessage);
    }
  }

  bool get isSelfVerification => userId == client.userID;

  bool get canShowQrCode => possibleMethods.contains(EventTypes.QRShow);

  bool get canCompareSas => possibleMethods.contains(EventTypes.Sas);

  bool get appSupportsEmojis =>
      client.verificationMethods.contains(KeyVerificationMethod.emoji);

  Uint8List? get qrCodeBytes {
    final qrCode = this.qrCode;
    return qrCode == null ? null : Uint8List.fromList(qrCode.qrDataRawBytes);
  }
}
