import 'package:twake_chat/domain/presence/repositories/presence_repository.dart';

class PublishDoNotDisturbUseCase {
  const PublishDoNotDisturbUseCase(this._repository);

  final PresenceRepository _repository;

  Future<void> execute({required bool isOn}) =>
      _repository.publishDoNotDisturb(isOn: isOn);
}
