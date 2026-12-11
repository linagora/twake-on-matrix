import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/config/app_grid_config/app_grid_errors.dart';
import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/data/datasource_impl/app_grid/app_grid_datasource.provider.dart';
import 'package:twake_chat/domain/app_grid/exceptions/app_grid_exception.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';
import 'package:twake_chat/pages/app_grid/app_grid_applications_provider.dart';

import 'app_grid_applications_provider_test.mocks.dart';

@GenerateNiceMocks([MockSpec<AppGridDatasource>()])
void main() {
  late MockAppGridDatasource datasource;
  late ProviderContainer container;

  setUp(() {
    datasource = MockAppGridDatasource();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [appGridDatasourceProvider.overrideWithValue(datasource)],
    );
  });

  test('build_whenDatasourceLoads_exposesApplications', () async {
    // Arrange
    final applications = LinagoraApplications([]);
    when(datasource.getApplications()).thenAnswer((_) async => applications);

    // Act
    final result = await container.read(appGridApplicationsProvider.future);

    // Assert
    expect(result, same(applications));
  });

  test('build_whenDatasourceFails_exposesTypedError', () async {
    // Arrange
    when(datasource.getApplications()).thenThrow(ConfigurationNotFoundError());
    container.listen(appGridApplicationsProvider, (_, _) {});

    // Act
    final result = container.read(appGridApplicationsProvider.future);

    // Assert
    await expectLater(result, throwsA(isA<GetAppGridApplicationsException>()));
    expect(container.read(appGridApplicationsProvider).hasError, isTrue);
  });
}
