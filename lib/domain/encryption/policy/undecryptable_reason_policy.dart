import 'package:twake_chat/domain/encryption/entities/undecryptable_reason.dart';

class UndecryptableReasonPolicy {
  const UndecryptableReasonPolicy();

  static const Set<String> _keyReceivingMemberships = {'join', 'invite'};

  UndecryptableReason resolve({
    required String? membershipAtEvent,
    required bool isKeyMissing,
    required bool isDeviceVerified,
    required bool isChannelCorrupted,
  }) {
    if (isChannelCorrupted) return UndecryptableReason.channelCorrupted;
    if (!isKeyMissing) return UndecryptableReason.other;
    if (membershipAtEvent != null &&
        !_keyReceivingMemberships.contains(membershipAtEvent)) {
      return UndecryptableReason.sentBeforeJoined;
    }
    if (!isDeviceVerified) return UndecryptableReason.deviceNotVerified;
    return UndecryptableReason.keyMissing;
  }
}
