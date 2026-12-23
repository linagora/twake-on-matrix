import 'package:characters/characters.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/domain/presence/repositories/own_status_repository.dart';

class SaveOwnStatusUseCase {
  const SaveOwnStatusUseCase(this._repository);

  final OwnStatusRepository _repository;

  Future<OwnStatusPublishResult> execute({
    required OwnStatus previous,
    required OwnStatus draft,
    required void Function(OwnStatus accepted) onAccepted,
  }) async {
    final next = draft.copyWith(message: _messageOf(previous, draft));
    final storedPreset = await _repository.readPreset();
    final wasOn = _repository.isDoNotDisturbOn;
    final isRuleChanged = await _applyDoNotDisturb(
      previous.preset,
      next.preset,
      isOn: wasOn,
    );
    Future<void> restoreRule() async {
      if (isRuleChanged) await _repository.setDoNotDisturb(wasOn);
    }

    try {
      await _repository.savePreset(next.preset);
    } on OwnStatusSaveException {
      await _undo([restoreRule], OwnStatusSaveException.new);
      rethrow;
    }
    onAccepted(next);
    try {
      return await _repository.publish(next);
    } on OwnStatusPublishException {
      await _undo([
        () => _repository.savePreset(storedPreset),
        restoreRule,
      ], OwnStatusPublishException.new);
      rethrow;
    }
  }

  Future<bool> _applyDoNotDisturb(
    StatusPreset previous,
    StatusPreset next, {
    required bool isOn,
  }) async {
    final isWanted = next == StatusPreset.doNotDisturb;
    final wasShown = previous == StatusPreset.doNotDisturb;
    if (isWanted == isOn && isWanted == wasShown) return false;
    await _repository.setDoNotDisturb(isWanted);
    return isWanted != isOn;
  }

  Future<void> _undo(
    List<Future<void> Function()> steps,
    OwnStatusException Function(Object undoFailure) failureCausedBy,
  ) async {
    OwnStatusException? undoFailure;
    for (final step in steps) {
      try {
        await step();
      } on OwnStatusException catch (e) {
        undoFailure ??= e;
      }
    }
    if (undoFailure != null) throw failureCausedBy(undoFailure);
  }

  String? _messageOf(OwnStatus previous, OwnStatus draft) {
    if (draft.message == previous.message) return previous.message;
    final cut = (draft.message ?? '')
        .trim()
        .characters
        .take(OwnStatus.maxMessageLength)
        .toString()
        .trim();
    return cut.isEmpty ? null : cut;
  }
}
