import 'dart:async';
import 'dart:typed_data';

import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/enum/key_verification/key_verification_code_enum.dart';

extension KeyVerificationExtension on KeyVerification {
  static const requestLifetime = Duration(minutes: 10);
  static const serverAnswerLimit = Duration(seconds: 10);

  Timer startLocalTimeout() => Timer(requestLifetime, () {
    if (!isDone) cancelEvenOffline(KeyVerificationCodeEnum.timeout);
  });

  Future<void> cancelEvenOffline(KeyVerificationCodeEnum reason) async {
    if (room != null && !await _isServerAnswering()) {
      if (!isDone) await cancel(reason.code, true);
      return;
    }
    if (isDone) return;
    try {
      await cancel(reason.code);
    } catch (error, stackTrace) {
      Logs().w('Verification cancel not sent', error, stackTrace);
      if (!isDone) await cancel(reason.code, true);
    }
  }

  Future<bool> _isServerAnswering() async {
    try {
      await client.getTokenOwner().timeout(serverAnswerLimit);
      return true;
    } catch (error, stackTrace) {
      Logs().w('No answer from the server', error, stackTrace);
      return false;
    }
  }

  Future<bool> confirmQrScan() async {
    if (room != null && !await _isServerAnswering()) return false;
    final otherKeys = client.userDeviceKeys[userId];
    final verifiedBefore = {
      for (final key in [
        otherKeys?.masterKey,
        otherKeys?.deviceKeys[deviceId],
      ].nonNulls)
        key: key.directVerified,
    };
    try {
      await acceptQRScanConfirmation();
      return true;
    } catch (error, stackTrace) {
      Logs().w('Verification confirmation not completed', error, stackTrace);
      verifiedBefore.forEach((key, value) => key.setDirectVerified(value));
      return false;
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
