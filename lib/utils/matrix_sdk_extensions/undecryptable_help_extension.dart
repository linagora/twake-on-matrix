import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/encryption/entities/undecryptable_reason.dart';
import 'package:twake_chat/domain/encryption/policy/undecryptable_reason_policy.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';

extension UndecryptableHelpExtension on Event {
  static const _policy = UndecryptableReasonPolicy();

  UndecryptableReason get undecryptableReason => _policy.resolve(
    membershipAtEvent: unsigned?.tryGet<String>('membership'),
    isKeyMissing: body == DecryptException.unknownSession,
    isDeviceVerified: !room.client.isUnknownSession,
    isChannelCorrupted: body == DecryptException.channelCorrupted,
  );

  String undecryptableHelp(L10n l10n) => switch (undecryptableReason) {
    UndecryptableReason.sentBeforeJoined => l10n.undecryptableHelpBeforeJoined,
    UndecryptableReason.deviceNotVerified => l10n.undecryptableHelp,
    UndecryptableReason.keyMissing => l10n.undecryptableHelpNoKey,
    UndecryptableReason.channelCorrupted ||
    UndecryptableReason.other => calcLocalizedBodyFallback(MatrixLocals(l10n)),
  };
}
