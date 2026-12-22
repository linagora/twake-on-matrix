import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';

class ProfileStatusMessage extends ConsumerWidget {
  const ProfileStatusMessage({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = ref
        .watch(personPresenceProvider(userId))
        .value
        ?.statusMessage;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: LinagoraSysColors.material().onSurface,
        ),
      ),
    );
  }
}
