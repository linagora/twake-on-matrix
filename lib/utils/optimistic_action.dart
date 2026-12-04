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

Future<void>? _sending;

@visibleForTesting
void resetOptimisticQueue() => _sending = null;

/// Shows [changes] at once, sends them after the changes started before, and
/// undoes those the server refuses behind an error toast that offers Retry
/// while [canRetry] holds (D43).
Future<void> runOptimistic(
  BuildContext context,
  List<OptimisticChange> changes, {
  required bool Function() canRetry,
}) async {
  final l10n = L10n.of(context)!;
  final applied = <OptimisticChange>[];
  try {
    for (final change in changes) {
      await change.apply();
      applied.add(change);
    }
  } catch (_) {
    for (final change in applied.reversed) {
      await _rollback(change);
    }
    rethrow;
  }
  final previous = _sending;
  final sent = previous == null
      ? _send(changes)
      : previous.then((_) => _send(changes));
  final queued = sent.then<void>((_) {}, onError: (_) {});
  _sending = queued;
  final failed = await sent;
  if (identical(_sending, queued)) _sending = null;
  if (failed.isEmpty || !context.mounted) return;
  TwakeSnackBar.show(
    context,
    l10n.changeNotSaved,
    kind: TwakeToastKind.error,
    action: TwakeToastAction(
      label: l10n.retry,
      onPressed: () {
        if (context.mounted && canRetry()) {
          runOptimistic(context, failed, canRetry: canRetry);
        }
      },
    ),
  );
}

Future<List<OptimisticChange>> _send(List<OptimisticChange> changes) async {
  final failed = <OptimisticChange>[];
  for (final change in changes) {
    try {
      await change.send();
    } catch (e, s) {
      Logs().w('runOptimistic: change refused, rolling back', e, s);
      failed.add(change);
      await _rollback(change);
    }
  }
  return failed;
}

Future<void> _rollback(OptimisticChange change) async {
  try {
    await change.rollback();
  } catch (e, s) {
    Logs().e('runOptimistic: rollback failed', e, s);
  }
}
