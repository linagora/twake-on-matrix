import 'dart:async';

import 'package:twake_chat/event/twake_inapp_event_types.dart';
import 'package:matrix/matrix.dart';

mixin OnProfileChangeMixin {
  StreamSubscription? onAccountDataSubscription;

  void listenOnProfileChangeStream({
    required Client client,
    void Function(Profile newProfile)? onProfileChanged,
  }) {
    onAccountDataSubscription = client.onAccountData.stream.listen((event) {
      if (event.type == TwakeInappEventTypes.uploadAvatarEvent) {
        final newProfile = Profile.fromJson(event.content);
        Logs().d(
          'TwakeHeader::_handleOnAccountDataSubscription() - newProfileAvatar: ${newProfile.avatarUrl}, newProfileDisplayName: ${newProfile.displayName}',
        );
        onProfileChanged?.call(newProfile);
      }
    });
  }
}
