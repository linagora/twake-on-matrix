import 'package:twake_chat/domain/direct_chat/repositories/ignored_users_repository.dart';

class UnblockUserUseCase {
  const UnblockUserUseCase(this._repository);

  final IgnoredUsersRepository _repository;

  /// Removes [userId] from the ignore list; throws the exceptions of
  /// [IgnoredUsersRepository.unblock].
  Future<void> execute(String userId) => _repository.unblock(userId);
}
