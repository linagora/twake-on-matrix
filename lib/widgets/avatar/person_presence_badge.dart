import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/widgets/avatar/presence_status_badge.dart';

/// The presence dot of [userId] on its avatar in a list, kept current by the
/// `/sync`.
class PersonPresenceBadge extends ConsumerWidget {
  const PersonPresenceBadge({
    super.key,
    required this.userId,
    required this.size,
    required this.child,
  });

  final String userId;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PresenceStatusBadge(
      presence: ref.watch(syncedPersonPresenceProvider(userId)).value,
      size: size,
      child: child,
    );
  }
}
