import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/encryption/entities/undecryptable_reason.dart';
import 'package:twake_chat/domain/encryption/policy/undecryptable_reason_policy.dart';

class _ReasonCase {
  const _ReasonCase({
    required this.description,
    required this.expected,
    this.membershipAtEvent,
    this.isKeyMissing = true,
    this.isDeviceVerified = true,
    this.isChannelCorrupted = false,
  });

  final String description;
  final UndecryptableReason expected;
  final String? membershipAtEvent;
  final bool isKeyMissing;
  final bool isDeviceVerified;
  final bool isChannelCorrupted;
}

class _UndecryptableReasonPolicyHarness {
  static const _policy = UndecryptableReasonPolicy();

  static const cases = [
    _ReasonCase(
      description:
          'returns sentBeforeJoined when the key is missing and the membership '
          'at the event is leave',
      membershipAtEvent: 'leave',
      isDeviceVerified: false,
      expected: UndecryptableReason.sentBeforeJoined,
    ),
    _ReasonCase(
      description:
          'returns keyMissing when the key is missing and the membership '
          'at the event is invite, as invited members receive the key',
      membershipAtEvent: 'invite',
      expected: UndecryptableReason.keyMissing,
    ),
    _ReasonCase(
      description:
          'returns sentBeforeJoined when the key is missing and the membership '
          'at the event is knock',
      membershipAtEvent: 'knock',
      expected: UndecryptableReason.sentBeforeJoined,
    ),
    _ReasonCase(
      description:
          'returns channelCorrupted when the channel is corrupted, '
          'whatever the membership at the event',
      membershipAtEvent: 'invite',
      isKeyMissing: false,
      isDeviceVerified: false,
      isChannelCorrupted: true,
      expected: UndecryptableReason.channelCorrupted,
    ),
    _ReasonCase(
      description:
          'returns deviceNotVerified when the key is missing on an unverified '
          'device',
      membershipAtEvent: 'join',
      isDeviceVerified: false,
      expected: UndecryptableReason.deviceNotVerified,
    ),
    _ReasonCase(
      description:
          'returns keyMissing when the key is missing on a verified device '
          'and the membership is unknown',
      expected: UndecryptableReason.keyMissing,
    ),
    _ReasonCase(
      description: 'returns other for another failure on a verified device',
      membershipAtEvent: 'join',
      isKeyMissing: false,
      expected: UndecryptableReason.other,
    ),
    _ReasonCase(
      description: 'returns other for another failure on an unverified device',
      membershipAtEvent: 'join',
      isKeyMissing: false,
      isDeviceVerified: false,
      expected: UndecryptableReason.other,
    ),
    _ReasonCase(
      description:
          'returns other for another failure on a message sent before '
          'the user joined',
      membershipAtEvent: 'leave',
      isKeyMissing: false,
      expected: UndecryptableReason.other,
    ),
  ];

  static void expectReason(_ReasonCase reasonCase) {
    expect(
      _policy.resolve(
        membershipAtEvent: reasonCase.membershipAtEvent,
        isKeyMissing: reasonCase.isKeyMissing,
        isDeviceVerified: reasonCase.isDeviceVerified,
        isChannelCorrupted: reasonCase.isChannelCorrupted,
      ),
      reasonCase.expected,
    );
  }
}

void main() {
  group('UndecryptableReasonPolicy.resolve', () {
    for (final reasonCase in _UndecryptableReasonPolicyHarness.cases) {
      test(
        reasonCase.description,
        () => _UndecryptableReasonPolicyHarness.expectReason(reasonCase),
      );
    }
  });
}
