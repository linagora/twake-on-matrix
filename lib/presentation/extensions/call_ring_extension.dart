import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

/// « Pierre is calling you », or « Clément · is calling you in General » in a
/// group, as Twake Space Chat says it (its D134).
extension CallRingText on CallRing {
  String get callerLabel => isDirect ? roomName ?? '' : callerName ?? senderId;

  String ringText(L10n l10n) {
    final room = roomName ?? '';
    return !isDirect && callerLabel != room
        ? l10n.callIsCallingIn(room)
        : l10n.callIsCalling;
  }
}
