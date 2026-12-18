import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_controller.dart';
import 'package:twake_chat/pages/my_status/widgets/my_status_form.dart';

class MyStatusPage extends ConsumerWidget {
  const MyStatusPage({super.key, required this.userId});

  final String userId;

  static Future<void> open(BuildContext context, String userId) =>
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => MyStatusPage(userId: userId),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final status = ref.watch(ownStatusControllerProvider(userId));
    return Scaffold(
      appBar: AppBar(leading: const CloseButton(), title: Text(l10n.myStatus)),
      body: _bodyFor(status, l10n, ref),
    );
  }

  Widget _bodyFor(AsyncValue<OwnStatus> status, L10n l10n, WidgetRef ref) {
    if (status.value case final saved?) {
      return MyStatusForm(userId: userId, saved: saved);
    }
    final hasFailed = status.hasError && !status.isLoading;
    if (!hasFailed) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.statusLoadFailed),
          TextButton(
            onPressed: () =>
                ref.invalidate(ownStatusControllerProvider(userId)),
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }
}
