import 'package:flutter/material.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/data/datasource_impl/app_grid/app_grid_datasource.provider.dart';
import 'package:twake_chat/domain/app_grid/exceptions/get_app_grid_applications_exception.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/app_grid/app_grid_applications_provider.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_item.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_overlay.dart';

final _applications = LinagoraApplications.fromJson({
  'apps': [
    {
      'appName': 'Twake Mail',
      'icon': 'ic_twake_mail.svg',
      'appLink': 'http://tmail.linagora.com/',
    },
  ],
});

class _FakeDatasource implements AppGridDatasource {
  _FakeDatasource(this._result);

  final Future<LinagoraApplications> Function() _result;

  @override
  Future<LinagoraApplications> getApplications() => _result();
}

void main() {
  Override datasource(Future<LinagoraApplications> Function() result) =>
      appGridDatasourceProvider.overrideWithValue(_FakeDatasource(result));

  group('appGridApplicationsProvider', () {
    test('build_whenDatasourceLoads_exposesApplications', () async {
      // Arrange
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [datasource(() async => _applications)],
      );

      // Act
      final result = await container.read(appGridApplicationsProvider.future);

      // Assert
      expect(result, _applications);
    });

    test('build_whenDatasourceFails_exposesTypedError', () async {
      // Arrange
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [datasource(() => Future.error(StateError('missing')))],
      );
      container.listen(appGridApplicationsProvider, (_, _) {});

      // Act
      await expectLater(
        container.read(appGridApplicationsProvider.future),
        throwsA(isA<GetAppGridApplicationsException>()),
      );

      // Assert
      expect(container.read(appGridApplicationsProvider).hasError, isTrue);
    });
  });

  group('AppGridDashboard', () {
    Future<void> pumpDashboard(
      WidgetTester tester,
      Future<LinagoraApplications> Function() result,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [datasource(result)],
          child: const MaterialApp(
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: Portal(child: Scaffold(body: AppGridDashboard())),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder gridButton() => find.byWidgetPredicate(
      (widget) => widget is TapRegion && widget.child is MouseRegion,
    );

    Future<void> closeGrid(WidgetTester tester) async {
      await tester.tap(gridButton().last);
      await tester.pumpAndSettle();
    }

    testWidgets('tapGridButton_whenLoaded_showsApplications', (tester) async {
      // Arrange
      await pumpDashboard(tester, () async => _applications);

      // Act
      await tester.tap(gridButton().last);
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(AppGridDashboardItem), findsOneWidget);
      expect(find.text('Mail'), findsOneWidget);
      await closeGrid(tester);
    });

    testWidgets('tapGridButton_whenLoadFails_showsNoOverlay', (tester) async {
      // Arrange
      await pumpDashboard(tester, () => Future.error(StateError('missing')));

      // Act
      await tester.tap(gridButton().last);
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(AppGridDashboardOverlay), findsNothing);
      await closeGrid(tester);
    });
  });
}
