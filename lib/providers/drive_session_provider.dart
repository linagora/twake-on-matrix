import 'package:twake_chat/data/drive/datasources_impl/sso_refresh_token_store.provider.dart';
import 'package:twake_chat/domain/drive/policy/drive_account_policy.provider.dart';
import 'package:twake_chat/domain/drive/usecases/resolve_drive_session_usecase.provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/sso_token_vault_provider.dart';

part 'drive_session_provider.g.dart';

/// The Drive session lives in memory only; its refresh token is the one part
/// kept across restarts, in `SsoRefreshTokenStore`. Separate from the Matrix
/// login on purpose: Matrix signs in through Synapse, which never hands this
/// app an id token.
@Riverpod(keepAlive: true)
class DriveSessionNotifier extends _$DriveSessionNotifier {
  Future<DriveSession>? _obtainFlight;
  Future<DriveSession>? _renewFlight;
  Future<DriveSession?>? _silentFlight;

  late _Turn _turn;

  @override
  DriveSession? build() {
    _turn = _Turn(ref.watch(activeUserIdProvider));
    _obtainFlight = null;
    _renewFlight = null;
    _silentFlight = null;
    return null;
  }

  /// Concurrent callers share one sign-in.
  ///
  /// Throws [DriveNotConfigured] when Drive is off, [DriveSessionSuperseded]
  /// when the account changed meanwhile, and the other [DriveException]s of
  /// `ResolveDriveSessionUseCase.execute`.
  Future<DriveSession> obtain() async {
    _requireEnabled();
    return _renewFlight ?? (_obtainFlight ??= _obtain(_turn));
  }

  /// For a token Drive refused. An in-flight obtain finishes first, so the
  /// refused token is not refreshed twice.
  Future<DriveSession> renew() async {
    _requireEnabled();
    return _renewFlight ??= _renew(_turn);
  }

  Future<DriveSession?> obtainSilently() async {
    if (!ref.read(driveConfigProvider).isEnabled) return null;
    final session =
        await (_renewFlight ??
            _obtainFlight ??
            (_silentFlight ??= _obtainSilently(_turn)));
    return session != null && _isOfCurrentSso(session.idToken) ? session : null;
  }

  Future<void> replaceRefreshToken(
    String used,
    String rotated, {
    required String userId,
    required String issuer,
  }) async {
    final session = state;
    if (session != null &&
        session.idToken.refreshToken == used &&
        userId == ref.read(activeUserIdProvider)) {
      state = session.copyWith(
        idToken: session.idToken.copyWith(refreshToken: rotated),
      );
    }
    try {
      final store = ref.read(ssoRefreshTokenStoreProvider);
      if (await store.read(userId, issuer: issuer) != used) return;
      await store.write(userId, rotated, issuer: issuer);
    } on Exception {
      Logs().w('DriveSessionNotifier::replaceRefreshToken: the store failed');
    }
  }

  Future<DriveSession?> _obtainSilently(_Turn turn) async {
    try {
      final issuer = ref.read(driveConfigProvider).ssoUrl;
      final useCase = ref.read(resolveDriveSessionUseCaseProvider);
      final current = _held() ?? await _stored(turn);
      final session = await useCase.executeSilently(current);
      if (session == null) return null;
      return await _adopt(turn, session, issuer: issuer, known: current);
    } finally {
      if (identical(turn, _turn)) _silentFlight = null;
    }
  }

  DriveIdToken? _held() {
    final userId = ref.read(activeUserIdProvider);
    final held =
        state?.idToken ??
        (userId == null ? null : ref.read(ssoTokenVaultProvider).of(userId));
    return held != null && _isOfCurrentSso(held) ? held : null;
  }

  bool _isOfCurrentSso(DriveIdToken token) =>
      token.issuer == ref.read(driveConfigProvider).ssoUrl;

  /// A store that fails is read as nothing kept: the user signs in again.
  Future<DriveIdToken?> _stored(_Turn turn) async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) return null;
    String? refreshToken;
    try {
      refreshToken = await ref
          .read(ssoRefreshTokenStoreProvider)
          .read(userId, issuer: ref.read(driveConfigProvider).ssoUrl);
    } on Exception {
      Logs().w('DriveSessionNotifier::_stored: the store failed');
    }
    if (!_isCurrent(turn)) throw const DriveSessionSuperseded();
    return refreshToken == null || refreshToken.isEmpty
        ? null
        : DriveIdToken.refreshOnly(refreshToken);
  }

  bool _isCurrent(_Turn turn) =>
      ref.mounted &&
      identical(turn, _turn) &&
      turn.userId == ref.read(activeUserIdProvider);

  void _requireEnabled() {
    if (!ref.read(driveConfigProvider).isEnabled) {
      throw const DriveNotConfigured();
    }
  }

  Future<DriveSession> _obtain(_Turn turn) async {
    try {
      await _settle(_silentFlight);
      if (!_isCurrent(turn)) throw const DriveSessionSuperseded();
      final current = _held() ?? await _stored(turn);
      return await _resolve(turn, current: current, refused: false);
    } finally {
      if (identical(turn, _turn)) _obtainFlight = null;
    }
  }

  Future<DriveSession> _renew(_Turn turn) async {
    try {
      await _settle(_obtainFlight ?? _silentFlight);
      if (!_isCurrent(turn)) throw const DriveSessionSuperseded();
      final current = _held() ?? await _stored(turn);
      return await _resolve(turn, current: current, refused: true);
    } finally {
      if (identical(turn, _turn)) _renewFlight = null;
    }
  }

  Future<void> _settle(Future<DriveSession?>? flight) async {
    try {
      await flight;
    } on DriveException {
      return;
    }
  }

  /// A store that fails does not fail the session: the next start signs in
  /// again.
  Future<void> _remember(
    _Owner owner,
    DriveSession session, {
    required DriveIdToken? known,
  }) async {
    final refreshToken = session.idToken.refreshToken;
    if (refreshToken == null || refreshToken == known?.refreshToken) return;
    try {
      await ref
          .read(ssoRefreshTokenStoreProvider)
          .write(owner.userId, refreshToken, issuer: owner.issuer);
    } on Exception {
      Logs().w('DriveSessionNotifier::_remember: the store failed');
    }
  }

  /// Drops what this account holds of another user's session, so the next use
  /// signs in again instead of refreshing it.
  Future<void> _forget(_Owner owner) async {
    ref.read(ssoTokenVaultProvider).remove(owner.userId);
    try {
      await ref.read(ssoRefreshTokenStoreProvider).delete(owner.userId);
    } on Exception {
      Logs().w('DriveSessionNotifier::_forget: the store failed');
    }
  }

  /// A session of someone else is neither used nor kept.
  bool _isOf(_Owner owner, DriveIdToken token) {
    final userId = owner.userId;
    final active = ref.read(activeMatrixClientProvider);
    final others = ref
        .read(accountClientsProvider)
        .where(
          (client) =>
              client.userID != userId &&
              client.homeserver?.origin == active?.homeserver?.origin,
        )
        .length;
    return ref
        .read(driveAccountPolicyProvider)
        .owns(
          token,
          localpart: userId.substring(1).split(':').first,
          otherAccountsOnServer: others,
        );
  }

  Future<DriveSession> _resolve(
    _Turn turn, {
    required DriveIdToken? current,
    required bool refused,
  }) async {
    // The SSO this sign-in talks to: the homeserver may change before it ends.
    final issuer = ref.read(driveConfigProvider).ssoUrl;
    final session = await ref
        .read(resolveDriveSessionUseCaseProvider)
        .execute(current: current, refused: refused);
    return _adopt(turn, session, issuer: issuer, known: current);
  }

  Future<DriveSession> _adopt(
    _Turn turn,
    DriveSession session, {
    required String issuer,
    required DriveIdToken? known,
  }) async {
    if (!_isCurrent(turn)) throw const DriveSessionSuperseded();
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) return state = session;
    final owner = _Owner(userId: userId, issuer: issuer);
    if (!_isOf(owner, session.idToken)) {
      Logs().w('DriveSessionNotifier::_adopt: the SSO signed in another user');
      await _forget(owner);
      throw const DriveSignInFailed(DriveSignInFailure.otherAccount);
    }
    ref.read(ssoTokenVaultProvider).remove(userId);
    await _remember(owner, session, known: known);
    if (!_isCurrent(turn)) throw const DriveSessionSuperseded();
    return state = session;
  }
}

final class _Turn {
  _Turn(this.userId);

  final String? userId;
}

/// The account a session is kept for, and the SSO that signed it in.
final class _Owner {
  const _Owner({required this.userId, required this.issuer});

  final String userId;
  final String issuer;
}
