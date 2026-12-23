import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/repositories/own_status_repository.dart';

class LoadOwnStatusUseCase {
  const LoadOwnStatusUseCase(this._repository);

  final OwnStatusRepository _repository;

  Future<OwnStatus> execute() async {
    final message = await _repository.readStatusMessage();
    final stored = await _repository.readPreset();
    return OwnStatus(preset: _shownPreset(stored), message: message);
  }

  StatusPreset _shownPreset(StatusPreset stored) {
    if (_repository.isDoNotDisturbOn) return StatusPreset.doNotDisturb;
    return stored == StatusPreset.doNotDisturb
        ? StatusPreset.available
        : stored;
  }
}
