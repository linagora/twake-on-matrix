import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/my_status/my_status_page.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_controller.dart';
import 'package:twake_chat/pages/my_status/widgets/status_preset_view.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

class OwnStatusEntry extends ConsumerWidget {
  const OwnStatusEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(activeUserIdProvider);
    if (userId == null) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    final status = ref.watch(ownStatusControllerProvider(userId)).value;
    final summary = _summaryOf(status, l10n);
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        leading: status?.preset.indicator() ?? const Icon(Icons.emoji_emotions),
        title: Text(l10n.setMyStatus),
        subtitle: summary == null
            ? null
            : Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          ref.read(ownStatusControllerProvider(userId).notifier).refresh();
          unawaited(MyStatusPage.open(context, userId));
        },
      ),
    );
  }

  String? _summaryOf(OwnStatus? status, L10n l10n) {
    if (status == null) return null;
    final message = status.message;
    if (message != null) return '${status.preset.label(l10n)} · $message';
    return status.preset == StatusPreset.available
        ? null
        : status.preset.label(l10n);
  }
}

class WithOwnStatusEntry extends StatelessWidget {
  const WithOwnStatusEntry(this.fields, {super.key});

  final Widget fields;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [fields, const OwnStatusEntry()],
  );
}
