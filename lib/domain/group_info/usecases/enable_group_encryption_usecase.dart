import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';

final class EnableGroupEncryptionUseCase {
  const EnableGroupEncryptionUseCase(this._repository);

  final GroupInfoRepository _repository;

  Future<void> execute(String roomId) async {
    try {
      await _repository.enableEncryption(roomId);
    } on Exception catch (e, s) {
      Error.throwWithStackTrace(EnableGroupEncryptionException(e), s);
    }
  }
}
