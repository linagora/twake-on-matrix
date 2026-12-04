import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/repository/tom_configurations_repository_impl.provider.dart';
import 'package:twake_chat/domain/exception/tom_configuration_not_found.dart';
import 'package:twake_chat/domain/model/tom_configurations.dart';
import 'package:twake_chat/domain/model/tom_server_information.dart';
import 'package:twake_chat/domain/repository/tom_configurations_repository.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/sso_logout_url_provider.dart';

const _authUrl = 'https://sso.example.com/oauth2/authorize';

ToMConfigurations _configurations({String? loginType, String? authUrl}) =>
    ToMConfigurations(
      tomServerInformation: ToMServerInformation(),
      authUrl: authUrl,
      loginType: loginType,
    );

class _FakeToMConfigurationsRepository extends Fake
    implements ToMConfigurationsRepository {
  _FakeToMConfigurationsRepository(this.stored);

  final Map<String, ToMConfigurations> stored;

  @override
  Future<ToMConfigurations> getTomConfigurations(String userId) async =>
      stored[userId] ?? (throw ToMConfigurationNotFound());
}

class _ActiveUser extends Notifier<String?> {
  _ActiveUser(this.initial);

  final String? initial;

  @override
  String? build() => initial;

  void switchTo(String? userId) => state = userId;
}

void main() {
  late NotifierProvider<_ActiveUser, String?> activeUser;

  ProviderContainer containerWith(
    Map<String, ToMConfigurations> stored, {
    String? userId = '@sso:x',
  }) {
    activeUser = NotifierProvider(() => _ActiveUser(userId));
    return ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeUserIdProvider.overrideWith((ref) => ref.watch(activeUser)),
        tomConfigurationsRepositoryProvider.overrideWithValue(
          _FakeToMConfigurationsRepository(stored),
        ),
      ],
    );
  }

  test('a token login gets the sign-out link of its SSO', () async {
    final container = containerWith({
      '@sso:x': _configurations(
        loginType: LoginType.mLoginToken,
        authUrl: _authUrl,
      ),
    });

    expect(
      await container.read(ssoLogoutUrlProvider.future),
      '$_authUrl?logout=1',
    );
  });

  test('a password login gets no sign-out link', () async {
    final container = containerWith({
      '@sso:x': _configurations(
        loginType: LoginType.mLoginPassword,
        authUrl: _authUrl,
      ),
    });

    expect(await container.read(ssoLogoutUrlProvider.future), isNull);
  });

  test('a token login without SSO server gets no sign-out link', () async {
    final container = containerWith({
      '@sso:x': _configurations(loginType: LoginType.mLoginToken),
    });

    expect(await container.read(ssoLogoutUrlProvider.future), isNull);
  });

  test('an account without ToM configuration gets no sign-out link', () async {
    final container = containerWith({});

    expect(await container.read(ssoLogoutUrlProvider.future), isNull);
  });

  test('nobody logged in gets no sign-out link', () async {
    final container = containerWith({}, userId: null);

    expect(await container.read(ssoLogoutUrlProvider.future), isNull);
  });

  test('the link follows the active account after a switch', () async {
    final container = containerWith({
      '@sso:x': _configurations(
        loginType: LoginType.mLoginToken,
        authUrl: _authUrl,
      ),
      '@password:x': _configurations(
        loginType: LoginType.mLoginPassword,
        authUrl: _authUrl,
      ),
    });
    container.listen(ssoLogoutUrlProvider, (_, _) {});
    expect(
      await container.read(ssoLogoutUrlProvider.future),
      '$_authUrl?logout=1',
    );

    container.read(activeUser.notifier).switchTo('@password:x');
    expect(await container.read(ssoLogoutUrlProvider.future), isNull);

    container.read(activeUser.notifier).switchTo('@sso:x');
    expect(
      await container.read(ssoLogoutUrlProvider.future),
      '$_authUrl?logout=1',
    );
  });
}
