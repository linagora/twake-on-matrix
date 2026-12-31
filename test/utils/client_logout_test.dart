import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/datasource/federation_configurations_datasource.dart';
import 'package:twake_chat/data/datasource/tom_configurations_datasource.dart';
import 'package:twake_chat/data/datasource_impl/federation_configurations_datasource_impl.dart';
import 'package:twake_chat/data/datasource_impl/tom_configurations_datasource_impl.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';
import 'package:twake_chat/data/repository/federation_configurations_repository_impl.dart';
import 'package:twake_chat/data/repository/tom_configurations_repository_impl.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/repository/federation_configurations_repository.dart';
import 'package:twake_chat/domain/repository/tom_configurations_repository.dart';
import 'package:twake_chat/utils/client_logout.dart';

import '../fake_client.dart';

class _ClearableDatabase extends MockDatabase {
  @override
  Future<void> clear() async {}

  @override
  Future<void> delete() async {}
}

void _registerUnavailableToMDatabase() {
  getIt
    ..registerLazySingletonAsync<HiveCollectionToMDatabase>(
      () async => throw Exception('the key of the ToM database is unavailable'),
    )
    ..registerSingleton<ToMConfigurationsDatasource>(
      HiveToMConfigurationDatasource(),
    )
    ..registerSingleton<FederationConfigurationsDatasource>(
      HiveFederationConfigurationsDatasourceImpl(),
    )
    ..registerSingleton<ToMConfigurationsRepository>(
      ToMConfigurationsRepositoryImpl(),
    )
    ..registerSingleton<FederationConfigurationsRepository>(
      FederationConfigurationsRepositoryImpl(),
    );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    _registerUnavailableToMDatabase();
  });
  tearDown(getIt.reset);

  for (final twakeSupported in [true, false]) {
    test('with an unavailable ToM database, logging out of a server '
        '${twakeSupported ? 'with' : 'without'} Twake completes and ends the '
        'session', () async {
      final requested = <String>[];
      final client =
          Client(
              'testclient',
              database: _ClearableDatabase(),
              httpClient: MockClient((request) async {
                requested.add(request.url.path);
                return http.Response('{}', 200);
              }),
            )
            ..homeserver = Uri.parse('https://example.org')
            ..accessToken = 'token'
            ..setUserId('@me:example.org');

      await logoutAndCleanUp(client, twakeSupported: twakeSupported);

      expect(requested, contains(endsWith('/logout')));
      expect(client.isLogged(), isFalse);
      expect(client.userID, isNull);
    });
  }
}
