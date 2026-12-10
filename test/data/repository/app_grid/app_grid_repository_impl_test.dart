import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/data/repository/app_grid/app_grid_repository_impl.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';

import 'app_grid_repository_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<AppGridDatasource>()])
void main() {
  test('getApplications_returnsDatasourceApplications', () async {
    // Arrange
    final applications = LinagoraApplications([]);
    final datasource = MockAppGridDatasource();
    when(datasource.getApplications()).thenAnswer((_) async => applications);
    final repository = AppGridRepositoryImpl(datasource);

    // Act
    final result = await repository.getApplications();

    // Assert
    expect(result, same(applications));
  });
}
