import 'package:matrix/matrix.dart';

extension ClientPresenceExtension on Client {
  PresenceType get ownPresenceType => allPushNotificationsMuted
      ? PresenceType.unavailable
      : PresenceType.online;

  PresenceType? syncPresenceFor(PresenceType? requested) =>
      allPushNotificationsMuted && requested != PresenceType.offline
      ? PresenceType.unavailable
      : requested;
}
