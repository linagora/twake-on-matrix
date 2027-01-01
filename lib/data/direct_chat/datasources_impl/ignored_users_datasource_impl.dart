import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/direct_chat/datasources/ignored_users_datasource.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/unblock_user_exception.dart';

class IgnoredUsersDatasourceImpl implements IgnoredUsersDatasource {
  const IgnoredUsersDatasourceImpl(this._client);

  // https://spec.matrix.org/v1.11/client-server-api/#mignored_user_list
  static const _ignoredUserListType = 'm.ignored_user_list';

  final Client? _client;

  @override
  Stream<bool> watchIsIgnored(String userId) async* {
    final client = _client;
    if (client == null) {
      yield false;
      return;
    }
    yield client.ignoredUsers.contains(userId);
    final ignoredListUpdates = client.onSync.stream.where(
      (update) =>
          update.accountData?.any(
            (data) => data.type == _ignoredUserListType,
          ) ??
          false,
    );
    yield* ignoredListUpdates.map((_) => client.ignoredUsers.contains(userId));
  }

  /// Saves the list by hand instead of `client.unignoreUser()`, which also
  /// clears the local cache.
  @override
  Future<void> unblock(String userId) async {
    final client = _client ?? (throw StateError('No active Matrix client'));
    if (!userId.isValidMatrixId) throw const UnblockUserInvalidIdException();
    final ignoredUsers = client.ignoredUsers;
    if (!ignoredUsers.remove(userId)) {
      throw const UnblockUserNotBlockedException();
    }
    try {
      await client.setAccountData(client.userID!, _ignoredUserListType, {
        'ignored_users': {
          for (final id in ignoredUsers) id: <String, Object?>{},
        },
      });
    } on Exception catch (e, s) {
      if (e is MatrixException && e.error == MatrixError.M_FORBIDDEN) {
        throw const UnblockUserForbiddenException();
      }
      Logs().e('IgnoredUsersDatasourceImpl::unblock() failed', e, s);
      throw UnblockUserFailedException(e);
    }
  }
}
