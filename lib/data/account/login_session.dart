import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/account/entities/account_id.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/presentation/model/client_login_state_event.dart';
import 'package:twake_chat/data/account/login_host.dart';
import 'package:twake_chat/data/account/rollback_removals.dart';

/// Where a login session is. The moves between states are the only ones the
/// code makes; any other move throws.
///
///     creating -> created -> loggingIn -> registering -> active
///                    ^            |             |
///                    |            v             v
///                    +--------- (failed login)  rollingBack -> disposed
///                                                    |
///                                                    +------> cleanupFailed
///
/// A session that keeps its client (the placeholder of a first login) goes back
/// to `created` after a rollback instead of `disposed`, ready for the next try.
///
/// [isLive]: the session still has work to do (not `active`, not `disposed`).
/// [isUsable]: a screen can use the client for a login try.
enum LoginSessionState {
  creating(isLive: true, isUsable: true),
  created(isLive: true, isUsable: true),
  loggingIn(isLive: true, isUsable: true),
  registering(isLive: true),
  active(),
  rollingBack(isLive: true),
  disposed(),
  cleanupFailed(isLive: true);

  const LoginSessionState({this.isLive = false, this.isUsable = false});

  final bool isLive;
  final bool isUsable;
}

/// A step of the rollback, in the order they run. A step that fails is
/// reported and retried until it works, and the steps after it wait: the
/// account is not dropped while a handler of it is alive.
///
/// A removal that is still pending does not stop the run: the removals own its
/// retry, so the step stays recorded and the steps after it run. The shared
/// state can therefore be put back while the account is still there.
///
/// Two steps never block, because the app works locally first: [removePush]
/// and [signOut] report a failure and the run goes on (the server session of
/// the account expires on its own).
enum _Cleanup {
  removePush,
  cancelSubscriptions,
  signOut,
  removeAccount,
  discardCandidate,
  restoreEffects,
  cancelListener,
  logoutLast,
}

/// A set-up that follows the login and does not decide it: when it fails the
/// account stays, the failure is reported, and the set-up is tried again.
enum _SetUp { tom, federation, recoveryKey, push }

/// The one owner of a client that is logging in: the placeholder of a first
/// login, or a candidate made for "add another account".
///
/// Every operation (create, register, set up, roll back, dispose) goes through
/// one queue and is awaited, so none of them runs against a state another one
/// is about to change. The login itself is a network call made by a screen; it
/// is tracked with [trackLogin] and awaited before the session is disposed.
/// [trackLogin] is the one exception to the queue: it only moves `created` and
/// `loggingIn` into each other, outside the queue.
class LoginSession {
  /// The session of a client that already exists. It does not listen for the
  /// login itself: the app's listener for that client hands the event to
  /// [onLoggedIn]. It only watches for `loggedOut`, to tell a new login of the
  /// client from a repeated `loggedIn` (the SDK sends one after a soft logout).
  /// The watch is cancelled when the session is replaced, so it does not stay
  /// listening after a new login on the same client.
  LoginSession.placeholder(this._host, Client client)
    : _client = client,
      keepsClient = true,
      _state = LoginSessionState.created {
    ready = Future.value(client);
    _loggedOutWatch = _host.listenLoginState(client, (state) {
      if (state == LoginState.loggedOut) _loggedOutSeen = true;
    });
  }

  /// Creates the candidate in the background; [ready] is its client.
  LoginSession.candidate(this._host)
    : keepsClient = false,
      _state = LoginSessionState.creating {
    ready = _enqueue(_create);
  }

  final LoginHost _host;
  final bool keepsClient;

  Client? _client;
  LoginSessionState _state;
  Future<void> _tail = Future<void>.value();
  Future<void> _login = Future<void>.value();

  /// True once [dispose] was called on a candidate: a login started after that
  /// would run while the candidate is thrown away.
  bool _disposeRequested = false;
  StreamSubscription<LoginState>? _loggedOutWatch;
  StreamSubscription<LoginState>? _loggedInSubscription;

  /// True once a kept client reported `loggedOut` since the last login this
  /// session accepted. Written by the listener, outside the queue; each queued
  /// [onLoggedIn] reads it when it runs.
  bool _loggedOutSeen = false;
  bool _accountAdded = false;

  /// True once the shared state (ToM, authorization, home server) was set for
  /// this candidate, before the account is active: the rollback puts the
  /// active account's state back.
  bool _effectsTouched = false;

  /// The home server of the login, read when the server accepted it: a set-up
  /// that is retried later uses it, not the one a new login screen picked.
  HomeserverSummary? _summary;

  /// The login type of the last [trackLogin], saved with the ToM configuration.
  String? _loginType;

  /// The home server of the client when the server accepted the login. The SDK
  /// can clear it on the client afterwards (a failed try signs it out), so a
  /// new login screen after a rollback reads it from here.
  Uri? get homeserver => _homeserver;
  Uri? _homeserver;
  Object? _cleanupError;
  final Set<_Cleanup> _failedCleanups = {};
  final Set<_SetUp> _failedSetUps = {};

  /// The client of the session, once it exists.
  late final Future<Client> ready;

  LoginSessionState get state => _state;
  Client get client =>
      _client ?? (throw StateError('The candidate is not created yet'));
  String get id => client.clientName;

  AccountId get _accountId => AccountId(id);

  /// True while the session still has work to do (see
  /// [LoginSessionState.isLive]).
  bool get isLive => _state.isLive;

  /// True when a screen can use the client for a login try.
  /// False once a discard was asked for: the next screen gets a new candidate.
  bool get isUsable => _state.isUsable && !_disposeRequested;

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final run = _tail.then((_) => operation());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  void _move(LoginSessionState next, Set<LoginSessionState> allowedFrom) {
    if (!allowedFrom.contains(_state)) {
      throw StateError('A login session cannot go from $_state to $next');
    }
    _state = next;
  }

  Future<Client> _create() async {
    try {
      _client = await _host.createCandidate();
    } catch (_) {
      _move(LoginSessionState.disposed, {LoginSessionState.creating});
      rethrow;
    }
    _move(LoginSessionState.created, {LoginSessionState.creating});
    _host.setPendingCandidate(_accountId);
    _listen();
    return client;
  }

  void _listen() {
    _loggedInSubscription = _host.listenLoginState(client, (state) {
      if (state == LoginState.loggedIn) unawaited(onLoggedIn(state));
    });
  }

  /// Runs [login] (a call of the login screen) and remembers it while it
  /// goes on. A login that fails leaves the session ready for another try.
  Future<T> trackLogin<T>(
    Future<T> Function() login, {
    required String loginType,
  }) {
    if (_disposeRequested) {
      throw StateError('Cannot log in: the session is being disposed');
    }
    if (_state == LoginSessionState.created) {
      _move(LoginSessionState.loggingIn, {LoginSessionState.created});
    } else if (_state != LoginSessionState.loggingIn) {
      throw StateError('Cannot log in while the session is $_state');
    }
    _loginType = loginType;
    final run = login();
    final settled = run.then<void>(
      (_) {},
      onError: (Object _) {
        if (_state == LoginSessionState.loggingIn) {
          _move(LoginSessionState.created, {LoginSessionState.loggingIn});
        }
      },
    );
    // Logins started together are all awaited before the session is disposed.
    _login = Future.wait([_login, settled]).then<void>((_) {});
    return run;
  }

  /// The server accepted the login: store the account and set it up. A failure
  /// at any step rolls the login back. Never throws.
  Future<void> onLoggedIn(LoginState loginState) => _enqueue(() async {
    if (_isNewLoginOfKeptClient) {
      _move(LoginSessionState.created, {LoginSessionState.active});
    }
    if (!_acceptsLogin) return; // a repeated event, or a session ending
    _loggedOutSeen = false;
    _summary = _host.loginHomeserverSummary;
    _homeserver = client.homeserver;
    _move(LoginSessionState.registering, {
      LoginSessionState.created,
      LoginSessionState.loggingIn,
    });
    _failedSetUps.clear();
    try {
      await (keepsClient
          ? _registerFirstAccount()
          : _registerAdditionalAccount());
    } catch (error, stackTrace) {
      await _rollBack(error, stackTrace);
      return;
    }
    _move(LoginSessionState.active, {LoginSessionState.registering});
    _emitLoggedIn(loginState);
    if (!keepsClient) {
      _release();
      await _cancelListenerReported();
    }
  });

  /// The kept client reported `loggedOut` since it became active: this is a new
  /// login of the same client, not a repeated event. The state of the client
  /// cannot tell: it holds a session again when the new `loggedIn` arrives.
  bool get _isNewLoginOfKeptClient =>
      _state == LoginSessionState.active && keepsClient && _loggedOutSeen;

  bool get _acceptsLogin =>
      _state == LoginSessionState.created ||
      _state == LoginSessionState.loggingIn;

  /// The event carries the client of this login: when a newer switch took the
  /// active place, the active client is another account's, and the screen of
  /// this login would ignore the event.
  void _emitLoggedIn(LoginState loginState) => _emit(
    ClientLoginStateEvent(
      client: client,
      loginState: loginState,
      multipleAccountLoginType: keepsClient
          ? MultipleAccountLoginType.firstLoggedIn
          : MultipleAccountLoginType.otherAccountLoggedIn,
    ),
  );

  /// Only the storing of the account, its registration and the start of its
  /// session decide a login; everything else is a [_SetUp] or a best-effort
  /// step, and the account stays when it fails.
  Future<void> _registerFirstAccount() async {
    _host.markFirstSyncDone();
    await _host.addAccount(_accountId);
    _accountAdded = true;
    _effectsTouched = true;
    await _setUp(_SetUp.tom);
    await _setUp(_SetUp.federation);
    await _host.activateCurrent();
    await _bestEffort('contact sync', () => _host.reSyncContacts());
  }

  Future<void> _registerAdditionalAccount() async {
    await _host.addAccount(_accountId);
    _accountAdded = true;
    await _host.registerSubscriptions(_accountId);
    final active = _host.clientByName(_accountId);
    if (active == null) throw StateError('No client named $id');
    _host.markFirstSyncDone();
    _effectsTouched = true;
    await _setUp(_SetUp.tom);
    await _setUp(_SetUp.federation);
    await _setUp(_SetUp.recoveryKey);
    if (!await _host.switchTo(active)) {
      throw StateError('Cannot switch to $id');
    }
    await _setUp(_SetUp.push);
    await _bestEffort('contact sync', _host.cancelContactSync);
    await _bestEffort('contact sync', () => _host.reSyncContacts());
  }

  /// Runs a set-up of the login; a failure is reported and the set-up waits
  /// for [retryCleanup].
  Future<void> _setUp(_SetUp setUp) async {
    try {
      await _runSetUp(setUp);
      _failedSetUps.remove(setUp);
    } catch (e, s) {
      _failedSetUps.add(setUp);
      _host.report(e, s, 'set-up $setUp of $id failed');
    }
  }

  Future<void> _runSetUp(_SetUp setUp) {
    final target = _host.clientByName(_accountId) ?? client;
    return switch (setUp) {
      _SetUp.tom => _host.setUpToM(target, _summary, _loginType),
      _SetUp.federation => _host.setUpFederation(target, _summary),
      _SetUp.recoveryKey => _host.syncRecoveryKey(target),
      _SetUp.push => _host.setUpAdditionalPush(target),
    };
  }

  /// A listener of the event that throws must not undo a login that worked
  /// or stop the rollback.
  void _emit(ClientLoginStateEvent event) {
    try {
      _host.emit(event);
    } catch (e, s) {
      _host.report(e, s, 'event of $id failed');
    }
  }

  Future<void> _bestEffort(String what, FutureOr<void> Function() step) async {
    try {
      await step();
    } catch (e, s) {
      _host.report(e, s, '$what of $id failed');
    }
  }

  /// Undoes the login. The account and the storage are only reported gone
  /// when they are: a step that fails leaves the session in `cleanupFailed`,
  /// is reported, and runs again on [retryCleanup]. `loginFailed` is sent only
  /// when nothing is left behind.
  Future<void> _rollBack(Object error, StackTrace stackTrace) async {
    _move(LoginSessionState.rollingBack, {
      LoginSessionState.registering,
      LoginSessionState.created,
      LoginSessionState.loggingIn,
    });
    _host.report(error, stackTrace, 'login of $id failed');
    _failedCleanups.addAll(_steps());
    if (await _runCleanup()) {
      _emit(_failure(MultipleAccountLoginType.loginFailed, error));
    } else {
      _emit(
        _failure(
          MultipleAccountLoginType.cleanupFailed,
          _cleanupError ?? error,
        ),
      );
    }
  }

  /// Runs the cleanup steps that are left from `rollingBack`. True when
  /// nothing is left behind (the session is `created` again, or `disposed`);
  /// false leaves it in `cleanupFailed`.
  Future<bool> _runCleanup() async {
    await _cleanUp();
    if (_failedCleanups.isEmpty) {
      _finishRollback();
      return true;
    }
    _move(LoginSessionState.cleanupFailed, {LoginSessionState.rollingBack});
    return false;
  }

  ClientLoginStateEvent _failure(MultipleAccountLoginType type, Object error) =>
      ClientLoginStateEvent(
        client: client,
        loginState: LoginState.loggedOut,
        multipleAccountLoginType: type,
        error: error,
      );

  /// What undoing this session takes, as far as it got.
  Set<_Cleanup> _steps() => {
    _Cleanup.signOut,
    if (_effectsTouched) _Cleanup.restoreEffects,
    if (keepsClient) ...[
      if (_accountAdded) _Cleanup.logoutLast,
    ] else ...[
      _Cleanup.removePush,
      _Cleanup.cancelSubscriptions,
      _host.isStored(_accountId)
          ? _Cleanup.removeAccount
          : _Cleanup.discardCandidate,
      _Cleanup.cancelListener,
    ],
  };

  /// Runs the steps that are left, in order. The first one that fails stops the
  /// run and stays for the next [retryCleanup]; a removal that is still pending
  /// stays too, but the run goes on.
  Future<void> _cleanUp() async {
    for (final step in _Cleanup.values) {
      if (!_failedCleanups.contains(step)) continue;
      try {
        await _run(step);
        _failedCleanups.remove(step);
      } on RemovalPendingException catch (e) {
        // The removals own the retry (the pending check keeps the same
        // removal from running twice at once), so this is expected, not a
        // failure to report. The step stays for the next retry, and the
        // steps after it (restoring the active account's effects, say) run.
        _cleanupError = e;
        continue;
      } catch (e, s) {
        _cleanupError = e;
        _host.report(e, s, 'cleanup $step of $id failed');
        return;
      }
    }
  }

  Future<void> _run(_Cleanup step) => switch (step) {
    _Cleanup.removePush => _bestEffort(
      'push removal',
      () => _host.removePush(_accountId),
    ),
    _Cleanup.cancelSubscriptions => _host.cancelSubscriptions(_accountId),
    _Cleanup.signOut => _bestEffort(
      'sign-out',
      () => _host.signOut(_accountId, quiet: keepsClient),
    ),
    _Cleanup.removeAccount => _host.removeAccount(_accountId),
    _Cleanup.discardCandidate => _host.discardCandidate(_accountId),
    _Cleanup.restoreEffects => _restoreActiveEffects(),
    _Cleanup.cancelListener => _cancelListener(),
    _Cleanup.logoutLast => _host.logoutLast(),
  };

  /// The login set the shared state before it was active: the account that is
  /// logged in and active now gets its own back, and with none the state goes
  /// back to "no account".
  Future<void> _restoreActiveEffects() async {
    final active = _host.activeClientName;
    if (active != null && active != id && _host.isLoggedIn(AccountId(active))) {
      await _host.applyEffects(_host.activeClient);
    } else {
      await _host.clearEffects();
    }
  }

  Future<void> _cancelListener() async {
    final subscription = _loggedInSubscription;
    if (subscription == null) return;
    await subscription.cancel();
    _loggedInSubscription = null;
  }

  /// Cancels the login listener of an account that is active; a failure is
  /// reported and the listener stays for [retryCleanup]. A listener that is
  /// still there only ignores a repeated `loggedIn`.
  Future<void> _cancelListenerReported() =>
      _bestEffort('login listener cancel', _cancelListener);

  void _finishRollback() {
    _cleanupError = null;
    _accountAdded = false;
    _effectsTouched = false;
    if (keepsClient) {
      // Ready for the next try; the quiet-logout marks stay until it logs in,
      // because the SDK can still report a logout after the sign-out.
      _move(LoginSessionState.created, {LoginSessionState.rollingBack});
    } else {
      _move(LoginSessionState.disposed, {LoginSessionState.rollingBack});
      _host.forgetQuiet(_accountId);
      _release();
    }
  }

  void _release() {
    if (_host.pendingCandidateId == _clientId) _host.setPendingCandidate(null);
  }

  String? get _clientId => _client?.clientName;

  /// True when [retryCleanup] has something to run: cleanup steps that
  /// failed, or, for an account that is active, a login listener that is still
  /// there or a set-up that failed.
  bool get needsRetry =>
      _state == LoginSessionState.cleanupFailed ||
      (_state == LoginSessionState.active &&
          (_loggedInSubscription != null || _failedSetUps.isNotEmpty));

  /// True when dropping this session would leak a listener or skip a retry.
  /// The logged-out watch of a placeholder is not part of [needsRetry]: it is
  /// open for the whole life of the session, and only [relinquish] closes it.
  bool get retainsWork => _loggedOutWatch != null || needsRetry;

  /// The session is being replaced by a new login on the same client. Cancels
  /// its listeners and retries the set-ups that failed, so neither is dropped.
  /// A set-up or a cancel that fails again stays for the next [relinquish].
  Future<void> relinquish() => _enqueue(_relinquish);

  /// The host that owns this session went away: closes the login listener and
  /// the logged-out watch. Queued, so a creation that is going on ends first
  /// and its listener is closed too. A cancel that fails is reported.
  Future<void> cancelListeners() => _enqueue(() async {
    await _cancelListenerReported();
    await _cancelLoggedOutWatch();
  });

  Future<void> _relinquish() async {
    await _cancelLoggedOutWatch();
    if (_state != LoginSessionState.active) return;
    await _cancelListenerReported();
    await _retrySetUps();
  }

  Future<void> _cancelLoggedOutWatch() =>
      _bestEffort('logged-out listener cancel', () async {
        final subscription = _loggedOutWatch;
        if (subscription == null) return;
        await subscription.cancel();
        _loggedOutWatch = null;
      });

  /// Runs again the cleanup steps that failed; for an active account, the
  /// listener cancel and the set-ups that failed. Does nothing otherwise.
  Future<void> retryCleanup() => _enqueue(() async {
    if (_state == LoginSessionState.active) {
      await _cancelListenerReported();
      await _retrySetUps();
      return;
    }
    if (_state != LoginSessionState.cleanupFailed) return;
    _move(LoginSessionState.rollingBack, {LoginSessionState.cleanupFailed});
    await _runCleanup();
  });

  /// The ToM and federation set-ups write the state of the active account, so
  /// they wait until this one is it. When the account is gone from the app the
  /// set-ups are dropped.
  Future<void> _retrySetUps() async {
    if (!_host.isStored(_accountId)) {
      _failedSetUps.clear();
      return;
    }
    for (final setUp in _failedSetUps.toList()) {
      final writesActive = setUp == _SetUp.tom || setUp == _SetUp.federation;
      if (writesActive && _host.activeClientName != id) continue;
      await _setUp(setUp);
    }
  }

  /// The user left the flow. Waits for a creation and for a login that is
  /// going on, then throws away a candidate that did not become an account.
  /// Calling it again, or twice at once, discards once: the calls run in turn
  /// and the second finds the session already disposed.
  Future<void> dispose() {
    if (!keepsClient) _disposeRequested = true;
    return _enqueue(_dispose);
  }

  Future<void> _dispose() async {
    await _login;
    switch (_state) {
      case LoginSessionState.created:
      case LoginSessionState.loggingIn:
        if (keepsClient) return;
        // The login worked: registering takes over.
        if (_host.isLoggedIn(_accountId)) return;
        _move(LoginSessionState.rollingBack, {
          LoginSessionState.created,
          LoginSessionState.loggingIn,
        });
        _failedCleanups.addAll(_steps());
        await _runCleanup();
      case LoginSessionState.cleanupFailed:
        _move(LoginSessionState.rollingBack, {LoginSessionState.cleanupFailed});
        await _runCleanup();
      case LoginSessionState.creating:
      case LoginSessionState.registering:
      case LoginSessionState.rollingBack:
      case LoginSessionState.active:
      case LoginSessionState.disposed:
        return;
    }
  }
}
