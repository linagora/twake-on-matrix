import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/model/federation_server/federation_configuration.dart';
import 'package:twake_chat/domain/exception/tom_configuration_not_found.dart';
import 'package:twake_chat/domain/model/tom_server_information.dart';
import 'package:twake_chat/domain/model/tom_configurations.dart';
import 'package:twake_chat/domain/repository/federation_configurations_repository.dart';
import 'package:twake_chat/domain/repository/tom_configurations_repository.dart';
import 'package:twake_chat/data/repository/federation_configurations_repository_impl.provider.dart';
import 'package:twake_chat/data/repository/tom_configurations_repository_impl.provider.dart';
import 'package:twake_chat/data/account/login_configuration_persister.dart';
import 'package:twake_chat/providers/login_configuration_persister_provider.dart';

class _Client extends Fake implements Client {
  _Client(this.userID);

  @override
  final String? userID;

  @override
  String get clientName => 'client';
}

class _Tom extends Fake implements ToMConfigurationsRepository {
  final saved = <String>[];
  final stored = <String, ToMConfigurations>{};
  Object? failure;
  Object? readFailure;
  Completer<void>? readGate;

  @override
  Future<ToMConfigurations> getTomConfigurations(String userId) async {
    final value = stored[userId];
    await readGate?.future;
    if (readFailure != null) throw readFailure!;
    return value ?? (throw ToMConfigurationNotFound());
  }

  @override
  Future<void> saveTomConfigurations(
    String userId,
    ToMConfigurations configurations,
  ) async {
    if (failure != null) throw failure!;
    saved.add(userId);
    stored[userId] = configurations;
  }
}

class _Federation extends Fake implements FederationConfigurationsRepository {
  final saved = <String>[];
  Object? failure;

  @override
  Future<void> saveFederationConfigurations(
    String userId,
    FederationConfigurations configurations,
  ) async {
    if (failure != null) throw failure!;
    saved.add(userId);
  }
}

class _Config extends Fake implements ToMConfigurations {}

class _FedConfig extends Fake implements FederationConfigurations {}

void main() {
  late _Tom tom;
  late _Federation federation;
  late LoginConfigurationPersister persister;

  setUp(() {
    tom = _Tom();
    federation = _Federation();
    persister = LoginConfigurationPersister(tom: tom, federation: federation);
  });

  test('saves the ToM configuration of the user', () async {
    await persister.saveToM(_Client('@a:s'), _Config());

    expect(tom.saved, ['@a:s']);
  });

  test('saves the federation configuration of the user', () async {
    await persister.saveFederation(_Client('@a:s'), _FedConfig());

    expect(federation.saved, ['@a:s']);
  });

  test('a ToM configuration that cannot be saved is an error', () async {
    tom.failure = StateError('disk');

    await expectLater(
      persister.saveToM(_Client('@a:s'), _Config()),
      throwsStateError,
    );
  });

  test('a federation configuration that cannot be saved is an error', () async {
    federation.failure = StateError('disk');

    await expectLater(
      persister.saveFederation(_Client('@a:s'), _FedConfig()),
      throwsStateError,
    );
  });

  test('a client without a user id is an error, not a silent skip', () async {
    await expectLater(
      persister.saveToM(_Client(null), _Config()),
      throwsStateError,
    );
    await expectLater(
      persister.saveFederation(_Client(null), _FedConfig()),
      throwsStateError,
    );
    expect(tom.saved, isEmpty);
    expect(federation.saved, isEmpty);
  });

  group('a restore', () {
    ToMConfigurations restored({String? loginType}) => ToMConfigurations(
      tomServerInformation: ToMServerInformation(),
      authUrl: 'https://sso',
      loginType: loginType,
    );

    test('keeps the login type stored for the user', () async {
      tom.stored['@a:s'] = restored(loginType: LoginType.mLoginToken);

      await persister.restoreToMOrLog(_Client('@a:s'), restored());

      expect(tom.stored['@a:s'], restored(loginType: LoginType.mLoginToken));
    });

    test('stores the configuration of a user with none', () async {
      await persister.restoreToMOrLog(_Client('@a:s'), restored());

      expect(tom.stored['@a:s'], restored());
    });

    test('saves nothing when the login type cannot be read', () async {
      tom.readFailure = StateError('disk');

      await persister.restoreToMOrLog(_Client('@a:s'), restored());

      expect(tom.saved, isEmpty);
    });

    test('logs a failure instead of throwing it', () async {
      tom.failure = StateError('disk');

      await persister.restoreToMOrLog(_Client('@a:s'), restored());
      await persister.restoreToMOrLog(_Client(null), restored());

      expect(tom.saved, isEmpty);
    });

    test('does not overwrite a login save that starts during it', () async {
      tom.readGate = Completer<void>();
      final restore = persister.restoreToMOrLog(_Client('@a:s'), restored());
      final login = persister.saveToM(
        _Client('@a:s'),
        restored(loginType: LoginType.mLoginToken),
      );
      await pumpEventQueue();
      tom.readGate!.complete();
      await Future.wait([restore, login]);

      expect(tom.stored['@a:s'], restored(loginType: LoginType.mLoginToken));
    });

    test('a failed save does not stop the next one', () async {
      tom.failure = StateError('disk');
      final failed = persister.saveToM(_Client('@a:s'), _Config());
      await expectLater(failed, throwsStateError);
      tom.failure = null;

      await persister.saveToM(_Client('@a:s'), _Config());

      expect(tom.saved, ['@a:s']);
    });
  });

  test('the provider builds it from the configuration repositories', () async {
    final container = ProviderContainer.test(
      overrides: [
        tomConfigurationsRepositoryProvider.overrideWithValue(tom),
        federationConfigurationsRepositoryProvider.overrideWithValue(
          federation,
        ),
      ],
    );

    await container
        .read(loginConfigurationPersisterProvider)
        .saveToM(_Client('@a:s'), _Config());
    await container
        .read(loginConfigurationPersisterProvider)
        .saveFederation(_Client('@a:s'), _FedConfig());

    expect(tom.saved, ['@a:s']);
    expect(federation.saved, ['@a:s']);
  });
}
