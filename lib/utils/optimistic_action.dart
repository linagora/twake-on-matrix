import 'dart:async';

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

  factory OptimisticChange.sendOnly(Future<void> Function() send) =>
      OptimisticChange(apply: _nothing, send: send, rollback: _nothing);

  OptimisticChange precededBy(Future<void> Function() beforeSend) =>
      OptimisticChange(
        apply: apply,
        send: () async {
          await beforeSend();
          await send();
        },
        rollback: rollback,
      );

  static Future<void> _nothing() async {}
}

final Map<Client, Future<void>> _sending = {};

@visibleForTesting
void resetOptimisticQueue() => _sending.clear();

/// Shows [changes] at once, sends them after the runs started before on
/// [client], and undoes those the server refuses behind an error toast that
/// offers Retry while [canRetry] holds (D43).
Future<void> runOptimistic(
  BuildContext context,
  List<OptimisticChange> changes, {
  required Client client,
  required bool Function() canRetry,
}) async {
  final l10n = L10n.of(context)!;
  final previous = _sending[client];
  final done = Completer<void>();
  _sending[client] = done.future;
  try {
    await _applyAll(changes);
    await previous;
    final failed = await _send(changes);
    if (failed.isNotEmpty && context.mounted) {
      _showRetryToast(context, l10n, failed, client, canRetry);
    }
  } finally {
    done.complete(previous);
    unawaited(done.future.then((_) => _releaseQueue(client, done.future)));
  }
}

void _releaseQueue(Client client, Future<void> marker) {
  if (identical(_sending[client], marker)) _sending.remove(client);
}

Future<void> _applyAll(List<OptimisticChange> changes) async {
  final applied = <OptimisticChange>[];
  try {
    for (final change in changes) {
      applied.add(change);
      await change.apply();
    }
  } catch (_) {
    for (final change in applied.reversed) {
      await _rollback(change);
    }
    rethrow;
  }
}

void _showRetryToast(
  BuildContext context,
  L10n l10n,
  List<OptimisticChange> failed,
  Client client,
  bool Function() canRetry,
) {
  TwakeSnackBar.show(
    context,
    l10n.changeNotSaved,
    kind: TwakeToastKind.error,
    action: TwakeToastAction(
      label: l10n.retry,
      onPressed: () {
        if (context.mounted && canRetry()) {
          runOptimistic(context, failed, client: client, canRetry: canRetry);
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
