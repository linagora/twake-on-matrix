import 'package:twake_chat/domain/encryption/entities/undecryptable_reason.dart';

class UndecryptableReasonPolicy {
  const UndecryptableReasonPolicy();

  static const String _joinedMembership = 'join';

  UndecryptableReason resolve({
    required String? membershipAtEvent,
    required bool isKeyMissing,
    required bool isDeviceVerified,
    required bool isChannelCorrupted,
  }) {
    if (membershipAtEvent != null && membershipAtEvent != _joinedMembership) {
      return UndecryptableReason.sentBeforeJoined;
    }
    if (isChannelCorrupted) return UndecryptableReason.channelCorrupted;
    if (!isDeviceVerified) return UndecryptableReason.deviceNotVerified;
    if (isKeyMissing) return UndecryptableReason.keyMissing;
    return UndecryptableReason.other;
  }
}
