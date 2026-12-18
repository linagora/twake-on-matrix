import 'dart:async';
import 'dart:collection';

import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/usecases/save_attachment_to_drive_usecase.provider.dart';
import 'package:twake_chat/pages/drive_save/providers/drive_save_batch.provider.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_state.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

part 'drive_save_controller.g.dart';

@Riverpod(keepAlive: true)
class DriveSaveController extends _$DriveSaveController {
  final _runs = <DriveAttachmentRef, DriveRun>{};
  String? _userId;
  _SaveQueue _queue = _SaveQueue();

  @override
  Map<DriveAttachmentRef, DriveSaveState> build() {
    _userId = ref.watch(activeUserIdProvider);
    _queue = _SaveQueue();
    final account = ref.container.listen(
      activeUserIdProvider,
      (_, _) => ref.invalidateSelf(),
    );
    ref.onDispose(account.close);
    ref.onDispose(_cancelRuns);
    return const {};
  }

  Future<void> save(DriveAttachmentRef attachment) {
    if (_isBusy(attachment)) return Future.value();
    if (state[attachment] case DriveSaveSucceeded(file: final savedFile)) {
      _queue.addSaved(attachment, savedFile);
      if (!_queue.draining) unawaited(_drain(_queue));
      return Future.value();
    }
    final waiter = Completer<void>();
    _queue.waiting.add((attachment: attachment, waiter: waiter));
    _show(attachment, const DriveSaveState.saving());
    if (!_queue.draining) unawaited(_drain(_queue));
    return waiter.future;
  }

  Future<void> _drain(_SaveQueue queue) async {
    queue.startDraining();
    ref.read(driveSaveBatchProvider.notifier).start();
    if (queue.waiting.isEmpty) await Future<void>.value();
    while (_isLive(queue) && queue.waiting.isNotEmpty) {
      final (:attachment, :waiter) = queue.waiting.removeFirst();
      final saving = _saveOne(queue, attachment);
      waiter.complete(saving);
      await saving.then<void>((_) {}, onError: (Object _) {});
    }
    final batch = queue.finishDraining();
    if (!_isLive(queue)) return;
    if (batch != const DriveSaveBatch()) {
      ref.read(driveSaveBatchProvider.notifier).publish(batch);
    }
  }

  Future<void> _saveOne(_SaveQueue queue, DriveAttachmentRef attachment) async {
    final running = Stopwatch()..start();
    final reportFailure = ref.read(reportFailureProvider);
    final run = _start(attachment, const DriveSaveState.saving());
    DriveSaveState? next = const DriveSaveState.unconfirmed();
    var outcomeName = 'threw';
    try {
      final outcome = await ref
          .read(saveAttachmentToDriveUseCaseProvider)
          .execute(
            attachment,
            run: run,
            onReleaseFailed: () => reportFailure(
              StateError('A local attachment file was not released'),
              StackTrace.current,
              'DriveSaveController::save',
            ),
          );
      outcomeName = _nameOf(outcome);
      next = _stateAfterSave(outcome);
    } finally {
      Logs().i(
        'DriveSaveController::save: $outcomeName after '
        '${running.elapsedMilliseconds} ms',
      );
      if (_finish(attachment, run, next)) _record(queue, attachment, next);
    }
  }

  void _record(
    _SaveQueue queue,
    DriveAttachmentRef attachment,
    DriveSaveState? shown,
  ) {
    switch (shown) {
      case DriveSaveSucceeded(:final file):
        queue.addSaved(attachment, file);
      case DriveSaveFailed(:final failure):
        queue.addFailed(attachment, failure);
      case DriveSaveUnconfirmed():
        queue.addUnconfirmed(attachment);
      case null:
        _dropWaiting(queue);
      case DriveSaveInProgress():
        break;
    }
  }

  void _dropWaiting(_SaveQueue queue) {
    for (final attachment in queue.dropWaiting()) {
      _show(attachment, null);
    }
  }

  String _nameOf(DriveSaveOutcome outcome) => switch (outcome) {
    DriveSaved() => 'saved',
    DriveNotSaved(:final failure) => 'not saved, ${failure.name}',
    DriveSaveUnknown() => 'unconfirmed',
    DriveSaveCancelled() => 'cancelled',
  };

  DriveRun _start(DriveAttachmentRef attachment, DriveSaveState first) {
    late final DriveRun run;
    run = DriveRun(
      obtainSession: () async => _session(attachment, run).obtain(),
      renewSession: () async => _session(attachment, run).renew(),
    );
    _runs[attachment] = run;
    _show(attachment, first);
    return run;
  }

  DriveSessionNotifier _session(DriveAttachmentRef attachment, DriveRun run) {
    if (!_isCurrent(attachment, run)) throw const DriveSessionSuperseded();
    return ref.read(driveSessionProvider.notifier);
  }

  DriveSaveState? _stateAfterSave(DriveSaveOutcome outcome) =>
      switch (outcome) {
        DriveSaved(:final file) => DriveSaveState.saved(file),
        DriveNotSaved(:final failure) => DriveSaveState.notSaved(failure),
        DriveSaveUnknown() => const DriveSaveState.unconfirmed(),
        DriveSaveCancelled() => null,
      };

  bool _finish(
    DriveAttachmentRef attachment,
    DriveRun run,
    DriveSaveState? next,
  ) {
    if (!_isCurrent(attachment, run)) return false;
    _runs.remove(attachment);
    _show(attachment, next);
    return true;
  }

  bool _isBusy(DriveAttachmentRef attachment) => switch (state[attachment]) {
    DriveSaveInProgress() => true,
    DriveSaveSucceeded() ||
    DriveSaveFailed() ||
    DriveSaveUnconfirmed() ||
    null => false,
  };

  bool _isLive(_SaveQueue queue) =>
      !queue.closed && ref.mounted && ref.read(activeUserIdProvider) == _userId;

  bool _isCurrent(DriveAttachmentRef attachment, DriveRun run) =>
      ref.mounted &&
      ref.read(activeUserIdProvider) == _userId &&
      identical(_runs[attachment], run);

  void _show(DriveAttachmentRef attachment, DriveSaveState? next) {
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (key != attachment) key: value,
      attachment: ?next,
    };
  }

  void _cancelRuns() {
    for (final run in _runs.values) {
      run.cancellation.cancel();
    }
    _runs.clear();
    _queue.close();
  }
}

typedef _QueuedSave = ({DriveAttachmentRef attachment, Completer<void> waiter});

class _SaveQueue {
  final waiting = Queue<_QueuedSave>();
  DriveSaveBatch batch = const DriveSaveBatch();
  bool draining = false;
  bool closed = false;

  void addSaved(DriveAttachmentRef attachment, DriveSavedFile file) {
    final rest = _batchWithout(attachment);
    batch = rest.copyWith(saved: {...rest.saved, attachment: file});
  }

  void addFailed(DriveAttachmentRef attachment, DriveSaveFailure failure) {
    final rest = _batchWithout(attachment);
    batch = rest.copyWith(failed: {...rest.failed, attachment: failure});
  }

  void addUnconfirmed(DriveAttachmentRef attachment) {
    final rest = _batchWithout(attachment);
    batch = rest.copyWith(unconfirmed: [...rest.unconfirmed, attachment]);
  }

  DriveSaveBatch _batchWithout(DriveAttachmentRef attachment) => batch.copyWith(
    saved: {...batch.saved}..remove(attachment),
    failed: {...batch.failed}..remove(attachment),
    unconfirmed: [...batch.unconfirmed]..remove(attachment),
  );

  void startDraining() => draining = true;

  DriveSaveBatch finishDraining() {
    draining = false;
    final taken = batch;
    batch = const DriveSaveBatch();
    return taken;
  }

  List<DriveAttachmentRef> dropWaiting() {
    final dropped = [for (final queued in waiting) queued.attachment];
    for (final queued in waiting) {
      queued.waiter.complete();
    }
    waiting.clear();
    return dropped;
  }

  void close() {
    closed = true;
    dropWaiting();
  }
}
