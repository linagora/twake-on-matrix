import 'dart:async';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/encryption/utils/base64_unpadded.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/enum/key_verification/key_verification_code_enum.dart';

extension KeyVerificationExtension on KeyVerification {
  static const requestLifetime = Duration(minutes: 10);
  static const serverAnswerLimit = Duration(seconds: 10);
  static final _isEnding = Expando<bool>();
  static final _unverifiedBeforeScan = Expando<Set<String?>>();

  Timer startLocalTimeout() => Timer(requestLifetime, () {
    if (!isDone) cancelEvenOffline(KeyVerificationCodeEnum.timeout);
  });

  Future<void> cancelEvenOffline(KeyVerificationCodeEnum reason) async {
    _isEnding[this] = true;
    if (room == null || await _isServerAnswering()) await _sendCancel(reason);
    if (!isDone) await cancel(reason.code, true);
    await removeTrustOfFailedScan();
  }

  Future<void> cancelWhenLeft() async {
    if (isDone || (_isEnding[this] ?? false)) return;
    await cancelEvenOffline(KeyVerificationCodeEnum.user);
  }

  Future<void> _sendCancel(KeyVerificationCodeEnum reason) async {
    if (isDone) return;
    try {
      await send(EventTypes.KeyVerificationCancel, {
        'reason': reason.code,
        'code': reason.code,
      }).timeout(serverAnswerLimit);
    } catch (error, stackTrace) {
      Logs().w('Verification cancel not sent', error, stackTrace);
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
    if (!await _isServerAnswering()) return false;
    if (_isEnding[this] ?? false) return false;
    if (state != KeyVerificationState.confirmQRScan) return false;
    final unverifiedBefore = _unverifiedKeys;
    try {
      await acceptQRScanConfirmation();
      return true;
    } catch (error, stackTrace) {
      Logs().w('Verification confirmation not completed', error, stackTrace);
      await _removeTrust(unverifiedBefore);
      return false;
    }
  }

  Future<void> removeTrustOfFailedScan() async {
    final unverifiedBefore = _unverifiedBeforeScan[this];
    if (unverifiedBefore == null || state != KeyVerificationState.error) return;
    await _removeTrust(unverifiedBefore);
  }

  Future<void> _removeTrust(Set<String?> ed25519Keys) async {
    for (final key in _keysToVerify) {
      if (!ed25519Keys.contains(key.ed25519Key)) continue;
      try {
        await key.setVerified(false, false);
      } catch (error, stackTrace) {
        Logs().e('Verification rollback not stored', error, stackTrace);
      }
    }
  }

  Set<String?> get _unverifiedKeys => {
    for (final key in _keysToVerify)
      if (!key.directVerified) key.ed25519Key,
  };

  Iterable<SignableKey> get _keysToVerify {
    final otherKeys = client.userDeviceKeys[userId];
    return [otherKeys?.masterKey, otherKeys?.deviceKeys[deviceId]].nonNulls;
  }

  Future<bool> startSasInstead() async {
    if (!await _isServerAnswering()) return false;
    if (_isEnding[this] ?? false) return false;
    if (state != KeyVerificationState.askChoice) return true;
    try {
      await continueVerification(EventTypes.Sas);
      return true;
    } catch (error, stackTrace) {
      Logs().w('Verification comparison not started', error, stackTrace);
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

  bool get canScanQrCode => possibleMethods.contains(EventTypes.QRScan);

  bool get offersQrCode => canShowQrCode || canScanQrCode;

  bool get canCompareSas => possibleMethods.contains(EventTypes.Sas);

  bool get appSupportsEmojis =>
      client.verificationMethods.contains(KeyVerificationMethod.emoji);

  Uint8List? get qrCodeBytes {
    final qrCode = this.qrCode;
    return !canShowQrCode || qrCode == null
        ? null
        : Uint8List.fromList(qrCode.qrDataRawBytes);
  }

  Future<bool> verifyScannedCode(Uint8List code) async {
    if (!await _isServerAnswering()) return false;
    if (_isEnding[this] ?? false) return false;
    if (state != KeyVerificationState.askChoice) return true;
    if (!_hasExpectedKeys(code)) {
      Logs().e('Scanned verification code not valid');
      await cancelEvenOffline(KeyVerificationCodeEnum.invalidKey);
      return true;
    }
    final unverifiedBefore = _unverifiedBeforeScan[this] = _unverifiedKeys;
    try {
      await continueVerification(EventTypes.Reciprocate, qrDataRawBytes: code);
    } catch (error, stackTrace) {
      Logs().e('Scanned verification code not usable', error, stackTrace);
      await _removeTrust(unverifiedBefore);
      if (!isDone) await cancelEvenOffline(KeyVerificationCodeEnum.invalidKey);
    }
    return true;
  }

  bool _hasExpectedKeys(Uint8List code) {
    const headerLength = 10;
    const keyLength = 32;
    if (code.length < headerLength) return false;
    final ownMasterKey = client.userDeviceKeys[client.userID]?.masterKey;
    final otherKeys = client.userDeviceKeys[userId];
    final mode = QRMode.values.firstWhereOrNull(
      (mode) => mode.code == code[KeyVerification.prefix.length + 1],
    );
    final (firstKey, secondKey) = switch (mode) {
      QRMode.verifyOtherUser when !isSelfVerification => (
        otherKeys?.masterKey?.ed25519Key,
        ownMasterKey?.ed25519Key,
      ),
      QRMode.verifySelfTrusted when isSelfVerification => (
        ownMasterKey?.ed25519Key,
        client.fingerprintKey,
      ),
      QRMode.verifySelfUntrusted when isSelfVerification => (
        otherKeys?.deviceKeys[deviceId]?.ed25519Key,
        ownMasterKey?.ed25519Key,
      ),
      _ => (null, null),
    };
    if (firstKey == null || secondKey == null) return false;
    final firstKeyStart =
        headerLength +
        ByteData.sublistView(code).getUint16(KeyVerification.prefix.length + 2);
    final secondKeyStart = firstKeyStart + keyLength;
    if (code.length < secondKeyStart + keyLength) return false;
    String keyAt(int start) =>
        encodeBase64Unpadded(code.sublist(start, start + keyLength));
    return keyAt(firstKeyStart) == firstKey &&
        keyAt(secondKeyStart) == secondKey;
  }

  Future<bool> canSignAfterScan() async {
    final crossSigning = encryption.crossSigning;
    return !crossSigning.enabled ||
        client.isUnknownSession ||
        await crossSigning.isCached();
  }
}

extension ScannedCodeExtension on Uint8List {
  bool get isVerificationCode {
    const prefix = KeyVerification.prefix;
    return length > prefix.length &&
        String.fromCharCodes(this, 0, prefix.length) == prefix;
  }
}
