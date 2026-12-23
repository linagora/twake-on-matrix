import 'dart:async';

import 'package:matrix/matrix.dart' show Client;
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import 'package:twake_chat/domain/drive/usecases/resolve_drive_session_usecase.provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/drive/datasources_impl/sso_refresh_token_store.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/sso_refresh_token_store_impl.dart';
import 'package:twake_chat/domain/drive/sources/sso_refresh_token_store.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/sso_access_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/policy/drive_platform_url_policy.dart';
import 'package:twake_chat/domain/drive/policy/id_token_expiry_policy.dart';
import 'package:twake_chat/domain/drive/sources/twake_sso_source.dart';
import 'package:twake_chat/domain/drive/usecases/resolve_drive_session_usecase.dart';
import 'fake_active_user_id.dart';
import 'fake_sso_refresh_token_store.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/providers/sso_token_vault_provider.dart';

final _now = DateTime.utc(2026, 11, 4);

enum _SessionPhase { absent, cached, obtaining, renewing }

enum _SessionOperation { obtain, renew, switchAccount }

/// A sign-in the test finishes by hand, to put two callers in flight at once.
class _GatedSsoSource implements TwakeSsoSource {
  final _pending = <Completer<DriveIdToken>>[];
  int get signIns => _pending.length;

  final refreshed = <String>[];
  DriveException? refreshFails;
  final issuer = _enabled.ssoUrl;

  @override
  Future<DriveIdToken> refresh(String refreshToken) async {
    refreshed.add(refreshToken);
    final failure = refreshFails;
    if (failure != null) throw failure;
    return DriveIdToken(
      value: 'refreshed-$refreshToken',
      expiresAt: _now.add(const Duration(hours: 1)),
      workplaceFqdn: 'alice.twake.example',
      refreshToken: refreshToken,
      issuer: issuer,
    );
  }

  @override
  Future<SsoAccessToken> accessTokenFor({
    required String refreshToken,
    required String audience,
    required Future<void> Function(String refreshToken) onRotated,
  }) => throw UnimplementedError();

  @override
  Future<DriveIdToken> signIn() {
    final completer = Completer<DriveIdToken>();
    _pending.add(completer);
    return completer.future;
  }

  /// The user the SSO names in a browser sign-in.
  String? subject;

  void complete(int index, String value, {String? refreshToken}) =>
      _pending[index].complete(
        DriveIdToken(
          value: value,
          subject: subject,
          expiresAt: _now.add(const Duration(hours: 1)),
          workplaceFqdn: 'alice.twake.example',
          refreshToken: refreshToken,
          issuer: issuer,
        ),
      );

  void fail(int index, DriveException error) =>
      _pending[index].completeError(error);
}

/// An account the app lists, on [homeserver].
class _Account extends Fake implements Client {
  _Account(this.userID, this.homeserver);

  @override
  final String userID;

  @override
  Uri? homeserver;
}

class _Accounts extends AccountClients {
  _Accounts(this.clients);

  final List<Client> clients;

  @override
  List<Client> build() => clients;
}

base class _SessionWrites extends ProviderObserver {
  final written = <DriveSession>[];

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    if (newValue is DriveSession) written.add(newValue);
  }
}

final _server = Uri.parse('https://matrix.example.org');

const _enabled = DriveConfig(
  ssoUrl: 'https://sso.example',
  ssoClientId: 'chat-mobile',
);

void main() {
  late _GatedSsoSource source;
  late FakeSsoRefreshTokenStore store;
  late DateTime now;

  ProviderContainer container({
    DriveConfig config = _enabled,
    DriveConfig Function()? readConfig,
    List<Client> accounts = const [],
    SsoRefreshTokenStore? secureStore,
    bool watched = true,
    List<ProviderObserver> observers = const [],
  }) {
    final c = ProviderContainer.test(
      retry: (_, _) => null,
      observers: observers,
      overrides: [
        activeMatrixClientProvider.overrideWithValue(
          _Account('@alice:example.org', _server),
        ),
        accountClientsProvider.overrideWith(() => _Accounts(accounts)),
        followFakeActiveUserId(),
        ssoRefreshTokenStoreProvider.overrideWithValue(secureStore ?? store),
        driveConfigProvider.overrideWith((_) => readConfig?.call() ?? config),
        resolveDriveSessionUseCaseProvider.overrideWith(
          (ref) => ResolveDriveSessionUseCase(
            ssoSource: source,
            urlPolicy: const DrivePlatformUrlPolicy(),
            expiryPolicy: const IdTokenExpiryPolicy(
              skew: Duration(seconds: 60),
            ),
            now: () => now,
          ),
        ),
      ],
    );
    if (watched) c.listen(driveSessionProvider, (_, _) {});
    return c;
  }

  void switchAccount(ProviderContainer c, String userId) =>
      c.read(fakeActiveUserIdProvider.notifier).switchTo(userId);

  setUp(() {
    source = _GatedSsoSource();
    store = FakeSsoRefreshTokenStore();
    now = _now;
  });

  group('DriveSessionNotifier.obtainSilently', () {
    const alice = '@alice:example.org';

    test('refreshes the stored token and keeps the session', () async {
      store.tokens[alice] = 'kept';
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);

      final session = await notifier.obtainSilently();
      final interactive = await notifier.obtain();

      expect(session?.idToken.value, 'refreshed-kept');
      expect(interactive, session);
      expect(source.refreshed, ['kept']);
      expect(source.signIns, 0);
    });

    test('gives nothing when only the browser could sign in', () async {
      final session = await container()
          .read(driveSessionProvider.notifier)
          .obtainSilently();

      expect(session, isNull);
      expect(source.signIns, 0);
    });

    test('gives nothing when the SSO refuses the stored token', () async {
      store.tokens[alice] = 'stale';
      source.refreshFails = const DriveSignInFailed(
        DriveSignInFailure.tokenEndpoint,
      );

      final session = await container()
          .read(driveSessionProvider.notifier)
          .obtainSilently();

      expect(session, isNull);
      expect(source.signIns, 0);
    });

    test('gives nothing when the server has no SSO', () async {
      store.tokens[alice] = 'kept';
      final c = container(
        config: const DriveConfig(ssoUrl: '', ssoClientId: ''),
      );

      expect(
        await c.read(driveSessionProvider.notifier).obtainSilently(),
        isNull,
      );
      expect(source.refreshed, isEmpty);
    });

    test(
      'a user action during a silent run waits for it, then signs in',
      () async {
        store.readGate = Completer<void>();
        final c = container();
        final notifier = c.read(driveSessionProvider.notifier);
        final silent = notifier.obtainSilently();
        final interactive = notifier.obtain();
        store.readGate!.complete();
        await pumpEventQueue();
        source.complete(0, 'from-browser');

        expect(await silent, isNull);
        expect((await interactive).idToken.value, 'from-browser');
        expect(source.signIns, 1);
      },
    );
  });

  group('DriveSessionNotifier with the refresh token of the secure store', () {
    const alice = '@alice:example.org';

    Future<DriveSession> obtainAfterSignIn(
      ProviderContainer c, {
      String? refreshToken,
    }) async {
      final pending = c.read(driveSessionProvider.notifier).obtain();
      await Future<void>.delayed(Duration.zero);
      source.complete(0, 'from-browser', refreshToken: refreshToken);
      return pending;
    }

    test(
      'refreshes the stored token after a restart and opens no browser',
      () async {
        store.tokens[alice] = 'kept';
        final c = container();

        final session = await c.read(driveSessionProvider.notifier).obtain();

        expect(session.idToken.value, 'refreshed-kept');
        expect(source.refreshed, ['kept']);
        expect(source.signIns, 0);
      },
    );

    test('refuses and forgets a sign-in of another user while another '
        'account of the server could be that user', () async {
      store.tokens[alice] = 'of-alice';
      source.refreshFails = const DriveSignInFailed(
        DriveSignInFailure.tokenEndpoint,
      );
      source.subject = 'bob';
      final c = container(accounts: [_Account('@bob:example.org', _server)]);

      await expectLater(
        obtainAfterSignIn(c),
        throwsA(
          isA<DriveSignInFailed>().having(
            (e) => e.reason,
            'reason',
            DriveSignInFailure.otherAccount,
          ),
        ),
      );
      expect(c.read(driveSessionProvider), isNull);
      expect(store.tokens[alice], isNull);
    });

    test('keeps a sign-in that names the account by its localpart', () async {
      source.subject = 'alice';
      final c = container(accounts: [_Account('@bob:example.org', _server)]);

      final session = await obtainAfterSignIn(c);

      expect(session.idToken.subject, 'alice');
    });

    test('never offers a token of another SSO to this one', () async {
      store.tokens[alice] = 'of-another-sso';
      store.issuers[alice] = 'https://another-sso.example';
      final c = container();

      final session = await obtainAfterSignIn(c);

      expect(source.refreshed, isEmpty);
      expect(session.idToken.value, 'from-browser');
    });

    test(
      'signs in with the browser when the SSO refuses the stored token',
      () async {
        store.tokens[alice] = 'stale';
        source.refreshFails = const DriveSignInFailed(
          DriveSignInFailure.tokenEndpoint,
        );
        final c = container();

        final session = await obtainAfterSignIn(c);

        expect(source.refreshed, ['stale']);
        expect(session.idToken.value, 'from-browser');
      },
    );

    test(
      'keeps the refresh token of a new sign-in for the next start',
      () async {
        final c = container();

        await obtainAfterSignIn(c, refreshToken: 'from-sso');

        expect(store.tokens[alice], 'from-sso');
      },
    );

    test('a token refreshed again is not written again', () async {
      store.tokens[alice] = 'kept';
      final c = container();

      await c.read(driveSessionProvider.notifier).obtain();

      expect(store.tokens[alice], 'kept');
      expect(store.writes, 0);
    });

    test('a store that cannot be read signs in with the browser', () async {
      store.failing = true;
      final c = container();

      final session = await obtainAfterSignIn(c);

      expect(session.idToken.value, 'from-browser');
    });

    test('a store that cannot be written does not fail the session', () async {
      final c = container();
      store.failing = true;

      final session = await obtainAfterSignIn(c, refreshToken: 'from-sso');

      expect(session.idToken.value, 'from-browser');
    });

    test('the token of another account is not used', () async {
      store.tokens['@bob:example.org'] = 'bobs';
      final c = container();

      await obtainAfterSignIn(c);

      expect(source.refreshed, isEmpty);
    });

    test('the tokens of the login come before the stored one', () async {
      store.tokens[alice] = 'kept';
      final c = container();
      c
          .read(ssoTokenVaultProvider)
          .put(
            alice,
            DriveIdToken(
              value: 'from-login',
              expiresAt: _now.add(const Duration(hours: 1)),
              workplaceFqdn: 'alice.twake.example',
              refreshToken: 'fresh',
              issuer: _enabled.ssoUrl,
            ),
          );

      final session = await c.read(driveSessionProvider.notifier).obtain();

      expect(session.idToken.value, 'from-login');
      expect(source.refreshed, isEmpty);
    });

    test('a switch while the store is read drops the stale answer', () async {
      store.tokens[alice] = 'kept';
      store.readGate = Completer<void>();
      final c = container();

      final pending = c.read(driveSessionProvider.notifier).obtain();
      final dropped = expectLater(
        pending,
        throwsA(isA<DriveSessionSuperseded>()),
      );
      await Future<void>.delayed(Duration.zero);
      switchAccount(c, '@bob:example.org');
      await Future<void>.delayed(Duration.zero);
      store.readGate!.complete();

      await dropped;
      expect(source.refreshed, isEmpty);
    });
  });

  group('DriveSessionNotifier.replaceRefreshToken', () {
    const alice = '@alice:example.org';
    const bob = '@bob:example.org';

    Future<ProviderContainer> signedIn() async {
      store.tokens[alice] = 'used';
      final c = container();
      await c.read(driveSessionProvider.notifier).obtainSilently();
      return c;
    }

    Future<void> rotate(ProviderContainer c, [String to = 'rotated']) => c
        .read(driveSessionProvider.notifier)
        .replaceRefreshToken(
          'used',
          to,
          userId: alice,
          issuer: _enabled.ssoUrl,
        );

    String? held(ProviderContainer c) =>
        c.read(driveSessionProvider)?.idToken.refreshToken;

    test('keeps the new token in the session and in the store', () async {
      final c = await signedIn();

      await rotate(c);

      expect(held(c), 'rotated');
      expect(store.tokens[alice], 'rotated');
    });

    test('after a switch, keeps it for the account that used it', () async {
      final c = await signedIn();
      switchAccount(c, bob);
      store.tokens[bob] = 'used';
      await c.read(driveSessionProvider.notifier).obtainSilently();

      await rotate(c);

      expect(held(c), 'used');
      expect(store.tokens, {alice: 'rotated', bob: 'used'});
    });

    test('keeps nothing for an account that logged out', () async {
      final c = await signedIn();
      switchAccount(c, bob);
      store.tokens.remove(alice);

      await rotate(c);

      expect(store.tokens, isEmpty);
    });

    test('a logout while it is kept leaves no token', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final secureStore = SsoRefreshTokenStoreImpl(
        const FlutterSecureStorage(),
      );
      await secureStore.write(alice, 'used', issuer: _enabled.ssoUrl);
      final c = container(secureStore: secureStore);

      final kept = rotate(c);
      await secureStore.delete(alice);
      await kept;

      expect(await secureStore.read(alice, issuer: _enabled.ssoUrl), isNull);
    });

    test('does not replace the token of a newer sign-in', () async {
      final c = await signedIn();
      await rotate(c);
      store.tokens[alice] = 'newer';

      await rotate(c, 'late');

      expect(held(c), 'rotated');
      expect(store.tokens[alice], 'newer');
    });
  });

  group('DriveSessionNotifier when the server changes its SSO', () {
    const moved = DriveConfig(
      ssoUrl: 'https://new-sso.example',
      ssoClientId: 'chat-mobile',
    );

    Future<(ProviderContainer, void Function())> signedIn() async {
      var config = _enabled;
      final c = container(readConfig: () => config);
      final obtained = c.read(driveSessionProvider.notifier).obtain();
      await pumpEventQueue();
      source.complete(0, 'old', refreshToken: 'of-old-sso');
      await obtained;
      return (
        c,
        () {
          config = moved;
          c.invalidate(driveConfigProvider);
        },
      );
    }

    test('does not hand over a session of the old one', () async {
      final (c, move) = await signedIn();
      move();

      final session = await c
          .read(driveSessionProvider.notifier)
          .obtainSilently();

      expect(session, isNull);
    });

    test('does not send it a refresh token of the old one', () async {
      final (c, move) = await signedIn();
      move();
      now = now.add(const Duration(hours: 2));

      await c.read(driveSessionProvider.notifier).obtainSilently();

      expect(source.refreshed, isEmpty);
    });

    test('does not hand over a sign-in that began on the old one', () async {
      var config = _enabled;
      final c = container(readConfig: () => config);
      final notifier = c.read(driveSessionProvider.notifier);
      final obtained = notifier.obtain();
      await pumpEventQueue();
      final silent = notifier.obtainSilently();
      config = moved;
      c.invalidate(driveConfigProvider);
      source.complete(0, 'old', refreshToken: 'of-old-sso');
      await obtained;

      expect(await silent, isNull);
    });
  });

  group('DriveSessionNotifier with the tokens of the login', () {
    DriveIdToken loginToken({
      String value = 'from-login',
      Duration left = const Duration(hours: 1),
      String? refreshToken = 'r1',
    }) => DriveIdToken(
      value: value,
      expiresAt: _now.add(left),
      workplaceFqdn: 'alice.twake.example',
      refreshToken: refreshToken,
      issuer: _enabled.ssoUrl,
    );

    test('uses the token the login stored and opens no browser', () async {
      final c = container();
      c.read(ssoTokenVaultProvider).put('@alice:example.org', loginToken());

      final session = await c.read(driveSessionProvider.notifier).obtain();

      expect(session.idToken.value, 'from-login');
      expect(source.signIns, 0);
    });

    test('refreshes an expired login token and opens no browser', () async {
      final c = container();
      c
          .read(ssoTokenVaultProvider)
          .put('@alice:example.org', loginToken(left: Duration.zero));

      final session = await c.read(driveSessionProvider.notifier).obtain();

      expect(session.idToken.value, 'refreshed-r1');
      expect(source.refreshed, ['r1']);
      expect(source.signIns, 0);
    });

    test('keeps the stored tokens when the first attempt fails', () async {
      final c = container();
      final vault = c.read(ssoTokenVaultProvider)
        ..put('@alice:example.org', loginToken(left: Duration.zero));
      source.refreshFails = const DriveOffline();

      await expectLater(
        c.read(driveSessionProvider.notifier).obtain(),
        throwsA(isA<DriveOffline>()),
      );

      expect(vault.of('@alice:example.org'), isNotNull);
    });

    test('ignores the tokens stored for another account', () async {
      final c = container();
      c.read(ssoTokenVaultProvider).put('@bob:example.org', loginToken());

      final pending = c.read(driveSessionProvider.notifier).obtain();
      await Future<void>.delayed(Duration.zero);
      source.complete(0, 'browser');

      expect((await pending).idToken.value, 'browser');
      expect(source.signIns, 1);
    });

    test('drops the stored tokens once the session holds them', () async {
      final c = container();
      final vault = c.read(ssoTokenVaultProvider)
        ..put('@alice:example.org', loginToken());

      await c.read(driveSessionProvider.notifier).obtain();

      expect(vault.of('@alice:example.org'), isNull);
    });

    test('renew refreshes the held token instead of opening the '
        'browser', () async {
      final c = container();
      c.read(ssoTokenVaultProvider).put('@alice:example.org', loginToken());
      final notifier = c.read(driveSessionProvider.notifier);
      await notifier.obtain();

      final renewed = await notifier.renew();

      expect(renewed.idToken.value, 'refreshed-r1');
      expect(source.signIns, 0);
    });

    test('the tokens of a login finishing before the account becomes '
        'active are still found', () async {
      final c = container();
      c.read(driveSessionProvider);
      c.read(fakeActiveUserIdProvider.notifier).switchTo('@carol:example.org');
      c.read(ssoTokenVaultProvider).put('@carol:example.org', loginToken());

      final session = await c.read(driveSessionProvider.notifier).obtain();

      expect(session.idToken.value, 'from-login');
    });
  });

  group('DriveSessionNotifier.obtain', () {
    test('two concurrent callers share one sign-in and one session', () async {
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);

      final first = notifier.obtain();
      final second = notifier.obtain();
      await Future<void>.delayed(Duration.zero);
      source.complete(0, 'token');
      final sessions = await Future.wait([first, second]);

      expect(source.signIns, 1);
      expect(sessions.first, same(sessions.last));
    });

    test('a later call reuses the token while it is usable', () async {
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);
      final first = notifier.obtain();
      await Future<void>.delayed(Duration.zero);
      source.complete(0, 'token');
      await first;

      final again = await notifier.obtain();

      expect(source.signIns, 1);
      expect(again.idToken.value, 'token');
      expect(c.read(driveSessionProvider)?.idToken.value, 'token');
    });

    test(
      'a failed sign-in leaves no session and the next call retries',
      () async {
        final c = container();
        final notifier = c.read(driveSessionProvider.notifier);
        final failing = notifier.obtain();
        await Future<void>.delayed(Duration.zero);
        source.fail(
          0,
          const DriveSignInFailed(DriveSignInFailure.tokenEndpoint),
        );
        await expectLater(failing, throwsA(isA<DriveSignInFailed>()));
        expect(c.read(driveSessionProvider), isNull);

        final retry = notifier.obtain();
        await Future<void>.delayed(Duration.zero);
        source.complete(1, 'second');

        expect((await retry).idToken.value, 'second');
        expect(source.signIns, 2);
      },
    );

    test('is not configured when Drive is off, and signs nothing in', () async {
      final c = container(
        config: const DriveConfig(ssoUrl: '', ssoClientId: ''),
      );

      await expectLater(
        c.read(driveSessionProvider.notifier).obtain(),
        throwsA(isA<DriveNotConfigured>()),
      );
      expect(source.signIns, 0);
    });

    test('drops the session of the previous account on a switch', () async {
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);
      final held = notifier.obtain();
      await Future<void>.delayed(Duration.zero);
      source.complete(0, 'alice');
      await held;
      expect(c.read(driveSessionProvider)?.idToken.value, 'alice');

      switchAccount(c, '@bob:example.org');
      await Future<void>.delayed(Duration.zero);

      expect(c.read(driveSessionProvider), isNull);
    });

    test('a sign-in that finishes after a switch is dropped', () async {
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);
      final inFlight = notifier.obtain();
      await Future<void>.delayed(Duration.zero);

      switchAccount(c, '@bob:example.org');
      await Future<void>.delayed(Duration.zero);
      source.complete(0, 'old-account');

      await expectLater(inFlight, throwsA(isA<DriveSessionSuperseded>()));
      expect(c.read(driveSessionProvider), isNull);
    });

    for (final operation in ['obtain', 'renew']) {
      test('$operation with no listener drops a sign-in that finishes after a '
          'switch and keeps nothing', () async {
        final writes = _SessionWrites();
        final c = container(watched: false, observers: [writes]);
        final drive = c.read(driveSessionProvider.notifier);
        final inFlight = operation == 'obtain' ? drive.obtain() : drive.renew();
        await pumpEventQueue();

        switchAccount(c, '@bob:example.org');
        source.complete(0, 'alice-token', refreshToken: 'alice-refresh');

        await expectLater(inFlight, throwsA(isA<DriveSessionSuperseded>()));
        expect(writes.written, isEmpty);
        expect(store.tokens, isEmpty);
        final vault = c.read(ssoTokenVaultProvider);
        expect(vault.of('@alice:example.org'), isNull);
        expect(vault.of('@bob:example.org'), isNull);
      });
    }

    test('a switch while the store is read, with no listener, drops the '
        'stale answer', () async {
      store.tokens['@alice:example.org'] = 'kept';
      store.readGate = Completer<void>();
      final writes = _SessionWrites();
      final c = container(watched: false, observers: [writes]);
      final pending = c.read(driveSessionProvider.notifier).obtain();
      final dropped = expectLater(
        pending,
        throwsA(isA<DriveSessionSuperseded>()),
      );
      await pumpEventQueue();

      switchAccount(c, '@bob:example.org');
      store.readGate!.complete();

      await dropped;
      expect(source.refreshed, isEmpty);
      expect(writes.written, isEmpty);
    });

    test('a queued renewal, with no listener, stops when the account '
        'changes', () async {
      final writes = _SessionWrites();
      final c = container(watched: false, observers: [writes]);
      final drive = c.read(driveSessionProvider.notifier);
      final obtaining = drive.obtain();
      await pumpEventQueue();
      final renewal = drive.renew();
      final staleObtain = expectLater(
        obtaining,
        throwsA(isA<DriveSessionSuperseded>()),
      );
      final staleRenew = expectLater(
        renewal,
        throwsA(isA<DriveSessionSuperseded>()),
      );

      switchAccount(c, '@bob:example.org');
      source.complete(0, 'alice-token', refreshToken: 'alice-refresh');

      await staleObtain;
      await staleRenew;
      expect(source.signIns, 1);
      expect(writes.written, isEmpty);
      expect(store.tokens, isEmpty);
      expect(store.reads, ['@alice:example.org']);
    });

    for (final watched in [true, false]) {
      final listener = watched ? 'a listener' : 'no listener';

      test('a switch while the new token is stored, with $listener, drops the '
          'session and keeps the token of its own account', () async {
        store.writeGate = Completer<void>();
        final writes = _SessionWrites();
        final c = container(watched: watched, observers: [writes]);
        final pending = c.read(driveSessionProvider.notifier).obtain();
        final dropped = expectLater(
          pending,
          throwsA(isA<DriveSessionSuperseded>()),
        );
        await pumpEventQueue();
        source.complete(0, 'alice-token', refreshToken: 'alice-refresh');
        await pumpEventQueue();

        switchAccount(c, '@bob:example.org');
        store.writeGate!.complete();

        await dropped;
        expect(writes.written, isEmpty);
        expect(c.read(driveSessionProvider), isNull);
        expect(store.tokens, {'@alice:example.org': 'alice-refresh'});
      });
    }

    test('a switch while the store fails to keep the new token drops the '
        'session', () async {
      store.writeGate = Completer<void>();
      final c = container();
      final dropped = expectLater(
        c.read(driveSessionProvider.notifier).obtain(),
        throwsA(isA<DriveSessionSuperseded>()),
      );
      await pumpEventQueue();
      source.complete(0, 'alice-token', refreshToken: 'alice-refresh');
      await pumpEventQueue();

      switchAccount(c, '@bob:example.org');
      store.failing = true;
      store.writeGate!.complete();

      await dropped;
      expect(c.read(driveSessionProvider), isNull);
    });

    test('a sign-in left behind by a switch away and back does not replace the '
        'newer session', () async {
      final c = container();
      final staleDropped = expectLater(
        c.read(driveSessionProvider.notifier).obtain(),
        throwsA(isA<DriveSessionSuperseded>()),
      );
      await pumpEventQueue();
      switchAccount(c, '@bob:example.org');
      await pumpEventQueue();
      switchAccount(c, '@alice:example.org');
      await pumpEventQueue();
      final fresh = c.read(driveSessionProvider.notifier).obtain();
      await pumpEventQueue();

      source.complete(1, 'newer');
      expect((await fresh).idToken.value, 'newer');
      source.complete(0, 'older');

      await staleDropped;
      expect(c.read(driveSessionProvider)?.idToken.value, 'newer');
    });

    for (final operation in ['obtain', 'renew']) {
      test('$operation of the next account, with no listener, starts its own '
          'sign-in while the previous one runs', () async {
        final c = container(watched: false);
        Future<DriveSession> start() {
          final drive = c.read(driveSessionProvider.notifier);
          return operation == 'obtain' ? drive.obtain() : drive.renew();
        }

        final staleDropped = expectLater(
          start(),
          throwsA(isA<DriveSessionSuperseded>()),
        );
        await pumpEventQueue();

        switchAccount(c, '@bob:example.org');
        final fresh = start();
        await pumpEventQueue();
        expect(source.signIns, 2);
        source.complete(1, 'bob-token');
        source.complete(0, 'alice-token');

        expect((await fresh).idToken.value, 'bob-token');
        await staleDropped;
        expect(c.read(driveSessionProvider)?.idToken.value, 'bob-token');
      });
    }

    test('obtain of the next account, with no listener, never refreshes the '
        'expired token of the previous one', () async {
      final c = container(watched: false);
      final signedIn = c.read(driveSessionProvider.notifier).obtain();
      await pumpEventQueue();
      source.complete(0, 'alice-token', refreshToken: 'alice-refresh');
      await signedIn;
      now = _now.add(const Duration(hours: 2));

      switchAccount(c, '@bob:example.org');
      final failed = expectLater(
        c.read(driveSessionProvider.notifier).obtain(),
        throwsA(isA<DriveSignInFailed>()),
      );
      await pumpEventQueue();

      expect(source.refreshed, isEmpty);
      expect(source.signIns, 2);
      source.fail(1, const DriveSignInFailed(DriveSignInFailure.tokenEndpoint));
      await failed;
    });

    test('after a switch the next caller signs in, not reuses', () async {
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);
      final stale = notifier.obtain();
      await Future<void>.delayed(Duration.zero);
      switchAccount(c, '@bob:example.org');
      await Future<void>.delayed(Duration.zero);

      final fresh = notifier.obtain();
      await Future<void>.delayed(Duration.zero);
      final staleDropped = expectLater(
        stale,
        throwsA(isA<DriveSessionSuperseded>()),
      );
      source.complete(1, 'new-account');
      source.complete(0, 'old-account');

      expect((await fresh).idToken.value, 'new-account');
      await staleDropped;
      expect(source.signIns, 2);
    });

    test('renewal starts after a failed obtain', () async {
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);
      final obtaining = notifier.obtain();
      await Future<void>.delayed(Duration.zero);
      final renewal = notifier.renew();
      final oldFailure = expectLater(
        obtaining,
        throwsA(isA<DriveSignInFailed>()),
      );
      source.fail(0, const DriveSignInFailed(DriveSignInFailure.tokenEndpoint));
      await oldFailure;
      await Future<void>.delayed(Duration.zero);
      expect(source.signIns, 2);

      source.complete(1, 'renewed');
      expect((await renewal).idToken.value, 'renewed');
    });

    test('a queued renewal stops when the account changes', () async {
      final c = container();
      final notifier = c.read(driveSessionProvider.notifier);
      final obtaining = notifier.obtain();
      await Future<void>.delayed(Duration.zero);
      final renewal = notifier.renew();
      final staleObtain = expectLater(
        obtaining,
        throwsA(isA<DriveSessionSuperseded>()),
      );
      final staleRenew = expectLater(
        renewal,
        throwsA(isA<DriveSessionSuperseded>()),
      );
      switchAccount(c, '@bob:example.org');
      await Future<void>.delayed(Duration.zero);
      source.complete(0, 'old-account');

      await staleObtain;
      await staleRenew;
      expect(source.signIns, 1);
      expect(c.read(driveSessionProvider), isNull);
    });
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<void> cacheFirstSession(DriveSessionNotifier notifier) async {
    final first = notifier.obtain();
    await settle();
    source.complete(0, 'cached');
    await first;
  }

  /// Puts [notifier] in [phase]; returns the sign-in still going on, if any.
  Future<({Future<DriveSession>? pending})> enter(
    DriveSessionNotifier notifier,
    _SessionPhase phase,
  ) async {
    Future<DriveSession>? pending;
    switch (phase) {
      case _SessionPhase.absent:
        break;
      case _SessionPhase.cached:
        await cacheFirstSession(notifier);
      case _SessionPhase.obtaining:
        pending = notifier.obtain();
        await settle();
      case _SessionPhase.renewing:
        await cacheFirstSession(notifier);
        pending = notifier.renew();
        await settle();
    }
    return (pending: pending);
  }

  Future<void> expectSwitchSupersedes(
    ProviderContainer c,
    Future<DriveSession>? pending,
  ) async {
    final stale = pending == null
        ? null
        : expectLater(pending, throwsA(isA<DriveSessionSuperseded>()));
    switchAccount(c, '@bob:example.org');
    await settle();
    if (pending != null) {
      source.complete(source.signIns - 1, 'stale');
      await stale;
    }
    expect(c.read(driveSessionProvider), isNull);
  }

  Future<void> expectRenewWaitsForSignIn(
    Future<DriveSession> action,
    Future<DriveSession>? pending,
  ) async {
    // Renewal waits for the current sign-in, then starts a fresh one.
    expect(source.signIns, 1);
    source.complete(0, 'refused');
    await pending;
    await settle();
    expect(source.signIns, 2);
    source.complete(1, 'renewed');
    expect((await action).idToken.value, 'renewed');
  }

  Future<void> expectNewSignIn(
    ProviderContainer c,
    Future<DriveSession> action,
    Future<DriveSession>? pending,
  ) async {
    final lastIndex = source.signIns - 1;
    expect(lastIndex, greaterThanOrEqualTo(0));
    source.complete(lastIndex, 'result');
    final result = await action;
    if (pending != null) expect(await pending, same(result));
    expect(result.idToken.value, 'result');
    expect(c.read(driveSessionProvider), same(result));
  }

  /// [obtain] or [renew] while in [phase].
  Future<void> expectCall(
    ProviderContainer c,
    _SessionPhase phase,
    _SessionOperation operation,
    Future<DriveSession>? pending,
  ) async {
    final notifier = c.read(driveSessionProvider.notifier);
    final action = operation == _SessionOperation.obtain
        ? notifier.obtain()
        : notifier.renew();
    await settle();
    final cachedObtain =
        phase == _SessionPhase.cached && operation == _SessionOperation.obtain;
    final renewDuringSignIn =
        phase == _SessionPhase.obtaining &&
        operation == _SessionOperation.renew;
    if (cachedObtain) {
      expect((await action).idToken.value, 'cached');
      expect(source.signIns, 1);
    } else if (renewDuringSignIn) {
      await expectRenewWaitsForSignIn(action, pending);
    } else {
      await expectNewSignIn(c, action, pending);
      expect(source.signIns, switch (phase) {
        _SessionPhase.absent || _SessionPhase.obtaining => 1,
        _SessionPhase.cached || _SessionPhase.renewing => 2,
      });
    }
  }

  group('DriveSessionNotifier state and operation matrix', () {
    for (final phase in _SessionPhase.values) {
      for (final operation in _SessionOperation.values) {
        test('${phase.name} x ${operation.name}', () async {
          final c = container();
          final notifier = c.read(driveSessionProvider.notifier);
          final pending = (await enter(notifier, phase)).pending;

          if (operation == _SessionOperation.switchAccount) {
            await expectSwitchSupersedes(c, pending);
          } else {
            await expectCall(c, phase, operation, pending);
          }
        });
      }
    }
  });
}
