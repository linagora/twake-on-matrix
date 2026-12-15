import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/config/app_grid_config/app_config_loader.dart';
import 'package:twake_chat/config/app_grid_config/app_grid_errors.dart';
import 'package:twake_chat/data/datasource_impl/app_grid/app_grid_datasource_impl.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';

import 'app_grid_datasource_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<AppConfigLoader>()])
void main() {
  late MockAppConfigLoader loader;

  setUp(() {
    loader = MockAppConfigLoader();
    Logs().outputEvents.clear();
  });

  bool loggedAnError() =>
      Logs().outputEvents.any((event) => event.level == Level.error);

  test('getApplications_whenLoaderThrowsException_logsAndRethrows', () async {
    // Arrange
    when(
      loader.load<LinagoraApplications>(any, any),
    ).thenThrow(ConfigurationNotFoundError());

    // Act
    final result = AppGridDatasourceImpl(loader).getApplications();

    // Assert
    await expectLater(result, throwsA(isA<ConfigurationNotFoundError>()));
    expect(loggedAnError(), isTrue);
  });

  test('getApplications_whenLoaderThrowsError_rethrowsWithoutLog', () async {
    // Arrange
    when(loader.load<LinagoraApplications>(any, any)).thenThrow(TypeError());

    // Act
    final result = AppGridDatasourceImpl(loader).getApplications();

    // Assert
    await expectLater(result, throwsA(isA<TypeError>()));
    expect(loggedAnError(), isFalse);
  });
}
