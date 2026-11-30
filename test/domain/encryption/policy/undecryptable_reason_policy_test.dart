import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/encryption/entities/undecryptable_reason.dart';
import 'package:twake_chat/domain/encryption/policy/undecryptable_reason_policy.dart';

void main() {
  const policy = UndecryptableReasonPolicy();

  UndecryptableReason resolve({
    String? membershipAtEvent,
    bool isKeyMissing = true,
    bool isDeviceVerified = true,
    bool isChannelCorrupted = false,
  }) => policy.resolve(
    membershipAtEvent: membershipAtEvent,
    isKeyMissing: isKeyMissing,
    isDeviceVerified: isDeviceVerified,
    isChannelCorrupted: isChannelCorrupted,
  );

  group('UndecryptableReasonPolicy.resolve', () {
    test(
      'returns sentBeforeJoined when the membership at the event is leave',
      () {
        expect(
          resolve(membershipAtEvent: 'leave', isDeviceVerified: false),
          UndecryptableReason.sentBeforeJoined,
        );
      },
    );

    test(
      'returns sentBeforeJoined when the membership at the event is invite',
      () {
        expect(
          resolve(membershipAtEvent: 'invite', isChannelCorrupted: true),
          UndecryptableReason.sentBeforeJoined,
        );
      },
    );

    test('returns channelCorrupted when the channel is corrupted', () {
      expect(
        resolve(
          membershipAtEvent: 'join',
          isKeyMissing: false,
          isDeviceVerified: false,
          isChannelCorrupted: true,
        ),
        UndecryptableReason.channelCorrupted,
      );
    });

    test('returns deviceNotVerified when the key is missing on an unverified '
        'device', () {
      expect(
        resolve(membershipAtEvent: 'join', isDeviceVerified: false),
        UndecryptableReason.deviceNotVerified,
      );
    });

    test('returns keyMissing when the key is missing on a verified device '
        'and the membership is unknown', () {
      expect(resolve(), UndecryptableReason.keyMissing);
    });

    test('returns other for another failure on a verified device', () {
      expect(
        resolve(membershipAtEvent: 'join', isKeyMissing: false),
        UndecryptableReason.other,
      );
    });
  });
}
