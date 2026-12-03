import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/message_link/policy/message_link_policy.provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

part 'room_link_provider.g.dart';

@riverpod
String roomLink(Ref ref, {required String roomId, required String? alias}) =>
    ref
        .watch(messageLinkPolicyProvider)
        .buildForRoom(
          roomId: roomId,
          alias: alias,
          userId: ref.watch(activeUserIdProvider),
        );
