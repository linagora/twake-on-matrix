import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

extension CallErrorText on CallException {
  String describe(L10n l10n) => switch (this) {
    CallServiceUnavailableException() => l10n.callErrorNoService,
    CallNoPermissionException() => l10n.callErrorNoPermission,
    CallRoomNotFoundException() ||
    CallAccountDataNotLoadedException() ||
    CallNoClientException() => l10n.callErrorRoomNotFound,
    CallTokenFailedException() => l10n.callErrorTokenFailed,
    CallMembershipFailedException() => l10n.callErrorMembershipFailed,
    CallConnectionFailedException() => l10n.callErrorConnectionFailed,
    CallMediaFailedException() => l10n.callErrorMediaFailed,
    CallEncryptionTurnedOnException() => l10n.callErrorEncryptionTurnedOn,
    CallDeclinedException() => l10n.callDeclined,
  };
}
