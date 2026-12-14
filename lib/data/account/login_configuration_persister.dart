import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/model/federation_server/federation_configuration.dart';
import 'package:twake_chat/domain/exception/tom_configuration_not_found.dart';
import 'package:twake_chat/domain/model/tom_configurations.dart';
import 'package:twake_chat/domain/repository/federation_configurations_repository.dart';
import 'package:twake_chat/domain/repository/tom_configurations_repository.dart';

/// Saves the ToM and federation configuration of a user that just logged in.
/// A failure is thrown: the login keeps the account, reports the failure and
/// runs the set-up again later.
class LoginConfigurationPersister {
  LoginConfigurationPersister({
    required ToMConfigurationsRepository tom,
    required FederationConfigurationsRepository federation,
  }) : _tom = tom,
       _federation = federation;

  final ToMConfigurationsRepository _tom;
  final FederationConfigurationsRepository _federation;

  // A restore reads the stored login type before it saves: the ToM saves of a
  // user run one at a time so that no login save lands in between.
  final _tomSaves = <String, Future<void>>{};

  Future<void> saveToM(Client client, ToMConfigurations configurations) async {
    final userId = _userId(client);
    await _inTurn(
      userId,
      () => _tom.saveTomConfigurations(userId, configurations),
    );
  }

  /// The save of an account switch or of a restore from the well-known: keeps
  /// the login type stored for the user, and saves nothing when it cannot be
  /// read. The account already works without it, so a failure is logged, not
  /// thrown.
  Future<void> restoreToMOrLog(
    Client client,
    ToMConfigurations restored,
  ) async {
    try {
      final userId = _userId(client);
      await _inTurn(userId, () async {
        final loginType = await _storedLoginType(userId);
        await _tom.saveTomConfigurations(
          userId,
          ToMConfigurations(
            tomServerInformation: restored.tomServerInformation,
            identityServerInformation: restored.identityServerInformation,
            authUrl: restored.authUrl,
            loginType: loginType,
          ),
        );
      });
    } catch (e, s) {
      Logs().w('LoginConfigurationPersister::restoreToMOrLog failed', e, s);
    }
  }

  Future<String?> _storedLoginType(String userId) async {
    try {
      return (await _tom.getTomConfigurations(userId)).loginType;
    } on ToMConfigurationNotFound {
      return null;
    }
  }

  Future<void> _inTurn(String userId, Future<void> Function() save) {
    final turn = (_tomSaves[userId] ?? Future<void>.value()).then(
      (_) => save(),
    );
    final settled = turn.then<void>((_) {}, onError: (_, _) {});
    _tomSaves[userId] = settled;
    unawaited(
      settled.then((_) {
        if (identical(_tomSaves[userId], settled)) _tomSaves.remove(userId);
      }),
    );
    return turn;
  }

  Future<void> saveFederation(
    Client client,
    FederationConfigurations configurations,
  ) async =>
      _federation.saveFederationConfigurations(_userId(client), configurations);

  String _userId(Client client) =>
      client.userID ??
      (throw StateError('${client.clientName} has no user id to save for'));
}
