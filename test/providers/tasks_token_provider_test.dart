import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/drive/datasources_impl/twake_sso_source.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/entities/sso_access_token.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/sources/twake_sso_source.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/providers/clock_provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/providers/tasks_token_provider.dart';

import 'fake_active_user_id.dart';

const _config = DriveConfig(
  ssoUrl: 'https://sso.example',
  ssoClientId: 'chat-mobile',
);

class _FakeSession extends DriveSessionNotifier {
  _FakeSession(this.refreshToken);

  final String? refreshToken;
  final replaced = <(String, String, String, String)>[];

  @override
  DriveSession? build() => null;

  @override
  Future<DriveSession?> obtainSilently() async => DriveSession(
    idToken: DriveIdToken(
      value: 'id',
      expiresAt: DateTime.utc(2027),
      refreshToken: refreshToken,
    ),
    platformUrl: Uri.parse('https://alice.example'),
  );

  @override
  Future<void> replaceRefreshToken(
    String used,
    String rotated, {
    required String userId,
    required String issuer,
  }) async => replaced.add((used, rotated, userId, issuer));

  @override
  Future<DriveSession> obtain() => throw StateError('a sign-in was asked');
}

class _FakeSso implements TwakeSsoSource {
  final asked = <(String, String)>[];
  Completer<void>? gate;
  DriveException? failure;
  String? rotated;
  late DateTime expiresAt;

  @override
  Future<SsoAccessToken> accessTokenFor({
    required String refreshToken,
    required String audience,
    required Future<void> Function(String refreshToken) onRotated,
  }) async {
    asked.add((refreshToken, audience));
    final value = 'token-${asked.length}';
    await gate?.future;
    final rotated = this.rotated;
    if (rotated != null) await onRotated(rotated);
    final failure = this.failure;
    if (failure != null) throw failure;
    return SsoAccessToken(value: value, expiresAt: expiresAt);
  }

  @override
  Future<DriveIdToken> refresh(String refreshToken) => throw StateError('no');

  @override
  Future<DriveIdToken> signIn() => throw StateError('a sign-in was asked');
}

void main() {
  late _FakeSso sso;
  late DateTime now;

  ProviderContainer container({
    String? refreshToken = 'refresh',
    bool watched = true,
  }) {
    final c = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        followFakeActiveUserId(),
        driveConfigProvider.overrideWithValue(_config),
        driveSessionProvider.overrideWith(() => _FakeSession(refreshToken)),
        twakeSsoSourceProvider(_config).overrideWithValue(sso),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    if (watched) c.listen(tasksTokenProvider, (_, _) {});
    return c;
  }

  Future<String> obtain(ProviderContainer c) =>
      c.read(tasksTokenProvider.notifier).obtain();

  setUp(() {
    now = DateTime.utc(2026, 12, 21, 12);
    sso = _FakeSso()..expiresAt = now.add(const Duration(hours: 1));
  });

  test('exchanges the session for the audience of Tasks, once', () async {
    final c = container();

    final tokens = await Future.wait([obtain(c), obtain(c)]);
    final later = await obtain(c);

    expect([...tokens, later], ['token-1', 'token-1', 'token-1']);
    expect(sso.asked, [('refresh', 'twaketasks')]);
  });

  test('exchanges again when the token is about to expire', () async {
    final c = container();
    await obtain(c);
    now = now.add(const Duration(minutes: 59, seconds: 30));

    expect(await obtain(c), 'token-2');
  });

  test('exchanges again after Tasks refused the token', () async {
    final c = container();
    await obtain(c);
    c.read(tasksTokenProvider.notifier).forget();

    expect(await obtain(c), 'token-2');
  });

  test('without a refresh token, fails and asks for no sign-in', () async {
    await expectLater(
      obtain(container(refreshToken: null)),
      throwsA(isA<TasksSignedOut>()),
    );
    expect(sso.asked, isEmpty);
  });

  test('a refused exchange fails and is tried again next time', () async {
    final c = container();
    sso.failure = const DriveSignInFailed(DriveSignInFailure.tokenEndpoint);
    await expectLater(obtain(c), throwsA(isA<TasksSignedOut>()));
    sso.failure = null;

    expect(await obtain(c), 'token-2');
  });

  for (final failure in const [
    DriveOffline(),
    DriveTimedOut(),
    DriveRateLimited(),
  ]) {
    test('${failure.runtimeType} does not ask to sign in', () async {
      sso.failure = failure;
      await expectLater(
        obtain(container()),
        throwsA(isA<TasksRequestFailed>()),
      );
    });
  }

  test('a token of the previous account is dropped', () async {
    final c = container();
    sso.gate = Completer();
    final pending = obtain(c);
    await pumpEventQueue();
    c.read(fakeActiveUserIdProvider.notifier).switchTo('@bob:example.org');
    c.read(tasksTokenProvider);
    final refused = expectLater(pending, throwsA(isA<TasksSignedOut>()));
    sso.gate!.complete();
    await refused;

    expect(c.read(tasksTokenProvider), isNull);
  });

  test('a switch nobody listened to drops the token being asked', () async {
    final c = container(watched: false);
    sso.gate = Completer();
    final pending = obtain(c);
    await pumpEventQueue();
    c.read(fakeActiveUserIdProvider.notifier).switchTo('@bob:example.org');
    final refused = expectLater(pending, throwsA(isA<TasksSignedOut>()));
    sso.gate!.complete();
    await refused;
  });

  test('a token already held is not given to the next account', () async {
    final c = container(watched: false);
    await obtain(c);
    c.read(fakeActiveUserIdProvider.notifier).switchTo('@bob:example.org');

    expect(await obtain(c), 'token-2');
  });

  test('a rotated refresh token goes back to the account that used it, even '
      'after a switch', () async {
    final c = container(watched: false);
    sso
      ..gate = Completer()
      ..rotated = 'rotated';
    final pending = obtain(c);
    await pumpEventQueue();
    final session = c.read(driveSessionProvider.notifier) as _FakeSession;
    c.read(fakeActiveUserIdProvider.notifier).switchTo('@bob:example.org');
    final refused = expectLater(pending, throwsA(isA<TasksSignedOut>()));
    sso.gate!.complete();
    await refused;

    expect(session.replaced, [
      ('refresh', 'rotated', '@alice:example.org', 'https://sso.example'),
    ]);
  });
}
