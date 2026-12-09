import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/data/datasource_impl/app_grid/app_grid_datasource.provider.dart';
import 'package:twake_chat/domain/app_grid/exceptions/get_app_grid_applications_exception.dart';
import 'package:twake_chat/domain/app_grid/usecases/get_app_grid_applications_usecase.provider.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';

class _FailingDatasource implements AppGridDatasource {
  @override
  Future<LinagoraApplications> getApplications() =>
      Future.error(StateError('missing asset'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer createContainer({List<Override> overrides = const []}) =>
      ProviderContainer.test(retry: (_, _) => null, overrides: overrides);

  test('execute_withBundledConfiguration_returnsConfiguredApps', () async {
    // Arrange
    final container = createContainer();

    // Act
    final result = await container
        .read(getAppGridApplicationsUseCaseProvider)
        .execute();

    // Assert
    expect(result.apps.map((app) => app.appName), [
      'Twake Mail',
      'Twake Drive',
    ]);
    expect(result.apps.map((app) => app.appUri.toString()), [
      'http://tmail.linagora.com/',
      'https://tdrive.linagora.com/',
    ]);
  });

  test(
    'execute_whenDatasourceFails_throwsGetAppGridApplicationsException',
    () async {
      // Arrange
      final container = createContainer(
        overrides: [
          appGridDatasourceProvider.overrideWithValue(_FailingDatasource()),
        ],
      );

      // Act
      final result = container
          .read(getAppGridApplicationsUseCaseProvider)
          .execute();

      // Assert
      await expectLater(
        result,
        throwsA(isA<GetAppGridApplicationsException>()),
      );
    },
  );
}
