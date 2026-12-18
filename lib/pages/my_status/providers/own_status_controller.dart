import 'dart:async';

import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_providers.dart';

part 'own_status_controller.g.dart';

@Riverpod(keepAlive: true)
class OwnStatusController extends _$OwnStatusController {
  OwnStatus? _confirmed;
  var _saves = 0;
  var _reads = 0;
  var _pending = 0;
  Future<void> _lastSave = Future.value();

  @override
  Future<OwnStatus> build(String userId) async {
    final changes = ref
        .watch(ownStatusChangesProvider(userId))
        .listen((_) => unawaited(_reload()), onError: _onChangesFailed);
    ref.onDispose(changes.cancel);
    final read = ++_reads;
    final status = await ref
        .watch(loadOwnStatusUseCaseProvider(userId))
        .execute();
    final isCurrent = read == _reads && _pending == 0;
    if (!isCurrent) return state.value ?? status;
    _confirm(status);
    return status;
  }

  void refresh() {
    if (state.hasValue) {
      unawaited(_reload());
    } else if (state.hasError) {
      ref.invalidateSelf();
    }
  }

  Future<void> _reload() async {
    if (_pending > 0) return;
    final saves = _saves;
    final read = ++_reads;
    try {
      final status = await ref
          .read(loadOwnStatusUseCaseProvider(userId))
          .execute();
      final isCurrent = saves == _saves && read == _reads;
      if (isCurrent) {
        _confirm(status);
        _show(AsyncData(status));
      }
    } on Exception catch (_, s) {
      Logs().w('Failed to read the own status again', null, s);
    }
  }

  Future<void> save(
    OwnStatus draft, {
    required void Function() onAccepted,
  }) async {
    _pending++;
    _saves++;
    final earlier = _lastSave;
    final done = Completer<void>();
    _lastSave = done.future;
    try {
      await earlier;
      if (ref.mounted) await _save(draft, onAccepted);
    } finally {
      done.complete();
      _pending--;
      if (ref.mounted && _pending == 0) unawaited(_reload());
    }
  }

  Future<void> _save(OwnStatus draft, void Function() onAccepted) async {
    final previous = state.requireValue;
    OwnStatus? accepted;
    try {
      final result = await ref
          .read(saveOwnStatusUseCaseProvider(userId))
          .execute(
            previous: previous,
            draft: draft,
            onAccepted: (status) {
              accepted = status;
              _show(AsyncData(status));
              onAccepted();
            },
          );
      if ((result, accepted) case (OwnStatusSent(), final status?)) {
        _confirm(status);
      }
    } on Exception {
      _show(AsyncData(_confirmed ?? previous));
      rethrow;
    }
  }

  void _confirm(OwnStatus status) {
    if (ref.mounted) _confirmed = status;
  }

  void _show(AsyncValue<OwnStatus> next) {
    if (ref.mounted) state = next;
  }

  void _onChangesFailed(Object error, StackTrace stackTrace) {
    if (error is! Exception) Error.throwWithStackTrace(error, stackTrace);
    Logs().w('Failed to watch the own status changes', error, stackTrace);
  }
}
