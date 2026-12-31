import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/config/app_constants.dart';
import 'package:twake_chat/data/drive/datasources_impl/twake_sso_source.provider.dart';
import 'package:twake_chat/domain/drive/entities/sso_access_token.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/clock_provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';

part 'tasks_token_provider.g.dart';

@Riverpod(keepAlive: true)
class TasksToken extends _$TasksToken {
  static const _expiryMargin = Duration(minutes: 1);

  Future<String>? _exchange;

  @override
  SsoAccessToken? build() {
    ref.watch(activeUserIdProvider);
    ref.watch(driveConfigProvider);
    _exchange = null;
    return null;
  }

  Future<String> obtain() {
    final held = state;
    if (held != null && _isUsable(held)) return Future.value(held.value);
    return _exchange ?? _start();
  }

  void forget() => state = null;

  bool _isUsable(SsoAccessToken token) => ref
      .read(clockProvider)()
      .isBefore(token.expiresAt.subtract(_expiryMargin));

  Future<String> _start() {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) return Future.error(const TasksSignedOut());
    late final Future<String> exchange;
    bool isCurrent() =>
        ref.mounted &&
        identical(_exchange, exchange) &&
        userId == ref.read(activeUserIdProvider);
    exchange = _exchangeToken(userId, isCurrent).whenComplete(() {
      if (isCurrent()) _exchange = null;
    });
    return _exchange = exchange;
  }

  Future<String> _exchangeToken(
    String userId,
    bool Function() isCurrent,
  ) async {
    try {
      final config = ref.read(driveConfigProvider);
      final ssoSource = ref.read(twakeSsoSourceProvider(config));
      final sessions = ref.read(driveSessionProvider.notifier);
      final session = await sessions.obtainSilently();
      if (!isCurrent()) throw const TasksSignedOut();
      final refreshToken = session?.idToken.refreshToken;
      if (refreshToken == null) throw const TasksSignedOut();
      final token = await ssoSource.accessTokenFor(
        refreshToken: refreshToken,
        audience: AppConstants.twakeTasksAudience,
        onRotated: (rotated) => sessions.replaceRefreshToken(
          refreshToken,
          rotated,
          userId: userId,
          issuer: config.ssoUrl,
        ),
      );
      if (!isCurrent()) throw const TasksSignedOut();
      state = token;
      return token.value;
    } on DriveException catch (failure) {
      throw switch (failure) {
        DriveOffline() ||
        DriveTimedOut() ||
        DriveRateLimited() => const TasksRequestFailed(),
        _ => const TasksSignedOut(),
      };
    }
  }
}
