import 'package:flutter/widgets.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

@immutable
class OptimisticChange {
  final Future<void> Function() apply;
  final Future<void> Function() send;
  final Future<void> Function() rollback;

  const OptimisticChange({
    required this.apply,
    required this.send,
    required this.rollback,
  });
}

/// Shows [changes] at once, sends them, and undoes those the server refuses
/// behind an error toast that offers Retry (D43).
Future<void> runOptimistic(
  BuildContext context,
  List<OptimisticChange> changes,
) async {
  final l10n = L10n.of(context)!;
  for (final change in changes) {
    await change.apply();
  }
  final failed = <OptimisticChange>[];
  for (final change in changes) {
    try {
      await change.send();
    } catch (e, s) {
      Logs().w('runOptimistic: change refused, rolling back', e, s);
      failed.add(change);
      await change.rollback();
    }
  }
  if (failed.isEmpty || !context.mounted) return;
  TwakeSnackBar.show(
    context,
    l10n.changeNotSaved,
    kind: TwakeToastKind.error,
    action: TwakeToastAction(
      label: l10n.retry,
      onPressed: () {
        if (context.mounted) runOptimistic(context, failed);
      },
    ),
  );
}
