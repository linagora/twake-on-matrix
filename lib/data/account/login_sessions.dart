import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/account/entities/account_id.dart';
import 'package:twake_chat/data/account/login_host.dart';
import 'package:twake_chat/data/account/login_session.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/utils/exception/homeserver_exception.dart';
import 'package:twake_chat/utils/logging/transient_error.dart';

/// The client a login screen uses, and what becomes of it. It finds the
/// placeholder or the pending candidate, or makes a candidate, and hands the
/// login events and the "user left" signal to the session that owns the
/// client.
///
/// `MatrixState` attaches its [LoginHost] in `initState`, before any login
/// screen exists, and releases it when it goes away: the sessions belong to
/// that host and end with it.
class LoginSessions {
  LoginSessions([this._attached]);

  LoginHost? _attached;
  final Map<String, LoginSession> _byId = {};
  LoginSession? _pending;
  HomeserverSummary? _homeserverSummary;
  String? _homeserverSummaryClient;
  int _summaryGeneration = 0;

  /// Sessions replaced by a new login that still have a listener or a set-up
  /// to retry. Dropping them would leak the listener and lose the set-up.
  final List<LoginSession> _replaced = [];

  Future<void>? _sessionCleanups;

  LoginHost get _host =>
      _attached ?? (throw StateError('The login host is not set yet'));

  /// Serves [host] from now on, with no session of a previous host: their
  /// listeners are cancelled.
  void attach(LoginHost host) {
    _attached = host;
    _dropSessions();
  }

  /// Takes [owner] out when its state goes away, so that the next
  /// `MatrixState` on the container starts with its own host. A host that
  /// someone else has attached since stays. The listeners of its sessions are
  /// cancelled.
  void release(LoginHost owner) {
    if (!identical(_attached, owner)) return;
    _attached = null;
    _dropSessions();
  }

  /// Forgets every session and cancels what they listen to, so a client of
  /// the host that went away does not call a session nobody holds. The cancel
  /// is queued behind the work of each session and does not block the caller.
  void _dropSessions() {
    final pending = _pending;
    final dropped = {..._byId.values, ..._replaced, ?pending};
    _byId.clear();
    _replaced.clear();
    _pending = null;
    _forgetHomeserverSummary();
    for (final session in dropped) {
      unawaited(session.cancelListeners());
    }
  }

  void _queueSessionCleanups(LoginHost host) {
    final previous = _sessionCleanups;
    late final Future<void> queued;
    queued = Future.wait([?previous, _retrySessionCleanupsInBackground(host)])
        .then((_) {
          if (identical(_sessionCleanups, queued)) _sessionCleanups = null;
        });
    _sessionCleanups = queued;
  }

  Future<Client> loginClient() async {
    final host = _host;
    unawaited(_retryRemovalsInBackground(host));
    _queueSessionCleanups(host);
    _forgetDisposed();
    final reusable = _reusableClient();
    if (reusable != null) return reusable;
    final pending = _pending;
    if (pending != null && pending.isUsable) return pending.ready;
    return _newCandidate(host);
  }

  /// The client the app already has for a login: the placeholder of a
  /// logged-out boot or the pending candidate, unless its owner cannot take a
  /// new login. A session that is still live but not usable (`cleanupFailed`,
  /// `registering`, `rollingBack`) would throw from [trackLogin]; a pending
  /// candidate that is no longer usable is the same. The caller then gets a
  /// new candidate, and the failed cleanup is retried on its own.
  ///
  /// A session that is `active` is still handed out. It is not usable, but it
  /// is not live either: the screen logs in again on that same client, and
  /// [trackLogin] replaces the session instead of throwing.
  Client? _reusableClient() {
    final reusable = _host.reusableClient;
    if (reusable == null) return null;
    final owner = _byId[reusable.clientName];
    if (owner == null) return reusable;
    final blocks =
        !owner.isUsable && (owner.isLive || identical(owner, _pending));
    return blocks ? null : reusable;
  }

  Future<Client> _newCandidate(LoginHost host) async {
    // After a rollback the failed session still holds the home server the
    // user picked: the new candidate takes it, as it has none yet.
    final retried = _pending?.homeserver;
    final session = _pending = LoginSession.candidate(host);
    final registered = session.ready.then<void>(
      (client) {
        client.homeserver ??= retried;
        _byId[client.clientName] = session;
      },
      onError: (_) {
        if (identical(_pending, session)) _pending = null;
      },
    );
    await registered;
    return session.ready;
  }

  /// Runs a login of a screen for [client] so that leaving waits for it.
  ///
  /// A live session is used at once. Replacing one that is not live waits
  /// until its listener is cancelled and its failed set-ups have been tried
  /// again, so the new login does not drop either.
  Future<T> trackLogin<T>(
    Client client,
    Future<T> Function() login, {
    required String loginType,
  }) {
    final cleanups = _sessionCleanups;
    if (cleanups == null) return _trackNow(client, login, loginType);
    return cleanups.then((_) => _trackNow(client, login, loginType));
  }

  Future<T> _trackNow<T>(
    Client client,
    Future<T> Function() login,
    String loginType,
  ) {
    final existing = _byId[client.clientName];
    if (existing != null && existing.isLive) {
      return existing.trackLogin(login, loginType: loginType);
    }
    return _trackOnPlaceholder(client, login, loginType);
  }

  Future<T> _trackOnPlaceholder<T>(
    Client client,
    Future<T> Function() login,
    String loginType,
  ) async {
    final existing = _byId[client.clientName];
    if (existing != null && !existing.isLive) {
      if (!_replaced.contains(existing)) _replaced.add(existing);
      await existing.relinquish();
      if (!existing.retainsWork) _replaced.remove(existing);
    }
    return _sessionOf(client).trackLogin(login, loginType: loginType);
  }

  /// The login state `loggedIn` of a client the app listens to (the boot
  /// placeholder, or an account that logs in again).
  ///
  /// A session that exists keeps the event: a candidate that is already
  /// active ignores a repeated one, and a client the app dropped gets none.
  Future<void> onLoggedIn(Client client, LoginState loginState) {
    if (_attached == null) return Future.value();
    final name = client.clientName;
    if (_host.clientByName(AccountId(name)) == null) return Future.value();
    var session = _byId[name];
    if (session == null || session.state == LoginSessionState.disposed) {
      session = _byId[name] = LoginSession.placeholder(_host, client);
    }
    return session.onLoggedIn(loginState);
  }

  /// Drops the sessions that ended, so attempts do not pile them up. A
  /// session that keeps its client is never disposed.
  void _forgetDisposed() => _byId.removeWhere(
    (_, session) => session.state == LoginSessionState.disposed,
  );

  /// The home server the login screens checked last, for the login that
  /// follows; kept until the login screens are left. It is never the active
  /// account's, which stays in `loginHomeserverSummaryProvider` until a login
  /// makes another one active.
  HomeserverSummary? get homeserverSummary => _homeserverSummary;

  /// [homeserverSummary] when it was checked on [client].
  HomeserverSummary? homeserverSummaryOf(Client client) =>
      _homeserverSummaryClient == client.clientName ? _homeserverSummary : null;

  /// Checks [homeserver] on the login [client] and keeps what it found for
  /// the login that follows. A check that ends after the user left, after a
  /// newer check started, or after [timeout], is not kept.
  Future<HomeserverSummary> checkHomeserver(
    Client client,
    Uri homeserver, {
    Duration? timeout,
  }) async {
    final generation = ++_summaryGeneration;
    try {
      final check = client.checkHomeserver(homeserver);
      final (discovery, versions, loginFlows, _) = timeout == null
          ? await check
          : await check.timeout(
              timeout,
              onTimeout: () => throw CheckHomeserverTimeoutException(),
            );
      final summary = HomeserverSummary(
        discoveryInformation: discovery,
        versions: versions,
        loginFlows: loginFlows,
      );
      if (generation == _summaryGeneration) {
        _homeserverSummary = summary;
        _homeserverSummaryClient = client.clientName;
      }
      return summary;
    } catch (e, s) {
      final message = 'LoginSessions::checkHomeserver: $homeserver';
      if (isTransientNetworkError(e)) {
        Logs().w(message, e, s);
      } else {
        Logs().wtf(message, e, s);
      }
      rethrow;
    }
  }

  void _forgetHomeserverSummary() {
    _homeserverSummary = null;
    _homeserverSummaryClient = null;
    _summaryGeneration++;
  }

  /// The user left the add-account flow: the pending candidate is thrown away
  /// unless it became an account, with the home server checked for it. Waits
  /// for what is going on, and shares a call made at the same time.
  Future<void> discardPending() async {
    _forgetHomeserverSummary();
    final pending = _pending;
    if (pending == null) return;
    await pending.dispose();
    if (!pending.isLive && identical(_pending, pending)) _pending = null;
  }

  /// A failure is reported, not thrown: nobody awaits this run, and the
  /// removals that failed stay recorded and run again.
  Future<void> _retryRemovalsInBackground(LoginHost host) async {
    try {
      await host.retryPendingRemovals();
    } catch (error, stackTrace) {
      host.report(error, stackTrace, 'retry of the failed removals');
    }
  }

  Future<void> _retrySessionCleanupsInBackground(LoginHost host) async {
    try {
      await _retrySessionCleanups();
    } catch (error, stackTrace) {
      host.report(error, stackTrace, 'retry of the failed cleanups');
    }
  }

  Future<void> _retrySessionCleanups() async {
    await Future.wait([
      for (final session in _byId.values.toList())
        if (session.needsRetry) session.retryCleanup(),
      for (final session in _replaced.toList()) session.relinquish(),
    ]);
    _replaced.removeWhere((session) => !session.retainsWork);
  }

  /// The session a screen logs in with: one that is live, else a new
  /// placeholder. Not the rule of [onLoggedIn], which also keeps an `active`
  /// session: an event is handed to the session that has the account, but a
  /// login try needs one that can still log in (`created`). Replacing an
  /// `active` session is done by [trackLogin], which cancels its listener and
  /// retries the set-ups that failed before this placeholder is created.
  LoginSession _sessionOf(Client client) {
    final existing = _byId[client.clientName];
    if (existing != null && existing.isLive) return existing;
    return _byId[client.clientName] = LoginSession.placeholder(_host, client);
  }

  /// The session of [id].
  @visibleForTesting
  LoginSession? sessionOf(String id) => _byId[id];
}
