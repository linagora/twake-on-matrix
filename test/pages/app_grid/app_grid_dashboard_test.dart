import 'package:flutter/material.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/config/app_grid_config/app_grid_errors.dart';
import 'package:twake_chat/data/datasource/app_grid/app_grid_datasource.dart';
import 'package:twake_chat/data/datasource_impl/app_grid/app_grid_datasource.provider.dart';
import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_item.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_overlay.dart';

import 'app_grid_dashboard_test.mocks.dart';

final _applications = LinagoraApplications.fromJson({
  'apps': [
    {
      'appName': 'Twake Mail',
      'icon': 'ic_twake_mail.svg',
      'appLink': 'http://tmail.linagora.com/',
    },
  ],
});

@GenerateNiceMocks([MockSpec<AppGridDatasource>()])
void main() {
  late MockAppGridDatasource datasource;

  setUp(() => datasource = MockAppGridDatasource());

  Future<void> pumpDashboard(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [appGridDatasourceProvider.overrideWithValue(datasource)],
        child: const MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Portal(child: Scaffold(body: AppGridDashboard())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder gridButton() => find
      .byWidgetPredicate(
        (widget) => widget is TapRegion && widget.child is MouseRegion,
      )
      .last;

  // Leaves the grid closed so the teardown does not unmount it open.
  Future<void> closeGrid(WidgetTester tester) async {
    await tester.tap(gridButton());
    await tester.pumpAndSettle();
  }

  testWidgets('tapGridButton_whenLoaded_showsApplications', (tester) async {
    // Arrange
    when(datasource.getApplications()).thenAnswer((_) async => _applications);
    await pumpDashboard(tester);

    // Act
    await tester.tap(gridButton());
    await tester.pumpAndSettle();
    final items = find.byType(AppGridDashboardItem).evaluate().length;
    final mailShown = find.text('Mail').evaluate().length;
    await closeGrid(tester);

    // Assert
    expect(items, 1);
    expect(mailShown, 1);
  });

  testWidgets('tapGridButton_whenLoadFails_showsNoOverlay', (tester) async {
    // Arrange
    when(datasource.getApplications()).thenThrow(ConfigurationNotFoundError());
    await pumpDashboard(tester);

    // Act
    await tester.tap(gridButton());
    await tester.pumpAndSettle();
    final overlays = find.byType(AppGridDashboardOverlay).evaluate().length;
    await closeGrid(tester);

    // Assert
    expect(overlays, 0);
  });
}
