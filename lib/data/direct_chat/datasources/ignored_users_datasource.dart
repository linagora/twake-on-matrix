import 'package:twake_chat/domain/direct_chat/exceptions/unblock_user_exception.dart';

abstract class IgnoredUsersDatasource {
  /// Emits whether [userId] is in the ignore list now, then on every change.
  Stream<bool> watchIsIgnored(String userId);

  /// Removes [userId] from the ignore list, or throws an
  /// [UnblockUserException].
  Future<void> unblock(String userId);
}
