import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/device_settings/exceptions/device_settings_exception.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.dart';
import 'package:twake_chat/domain/device_settings/usecases/fetch_devices_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/device_settings/device_settings.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

class _FakeClient extends Fake implements Client {
  @override
  Future<void> updateUserDeviceKeys({Set<String>? additionalUsers}) async {}
}

class _GatedFetchDevicesUseCase extends Fake
    implements FetchDevicesUseCase<Device> {
  final gate = Completer<List<Device>>();

  @override
  Future<List<Device>> execute() => gate.future;
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required Client? Function() activeClient,
  required FetchDevicesUseCase<Device> fetchDevices,
}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        activeMatrixClientProvider.overrideWith((ref) => activeClient()),
        fetchDevicesUseCaseProvider.overrideWithValue(fetchDevices),
      ],
      retry: (_, _) => null,
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const DevicesSettings(),
      ),
    ),
  );
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  testWidgets('a spinner is shown while the devices load', (tester) async {
    final client = _FakeClient();
    await _pumpScreen(
      tester,
      activeClient: () => client,
      fetchDevices: _GatedFetchDevicesUseCase(),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.error_outlined), findsNothing);
  });

  testWidgets('a failed load shows the error icon and the cause', (
    tester,
  ) async {
    final client = _FakeClient();
    final fetchDevices = _GatedFetchDevicesUseCase();
    await _pumpScreen(
      tester,
      activeClient: () => client,
      fetchDevices: fetchDevices,
    );
    await tester.pump();

    fetchDevices.gate.completeError(
      FetchDevicesException(Exception('network error')),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.error_outlined), findsOneWidget);
    expect(find.text('Exception: network error'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the client dropped while mounted: nothing is shown', (
    tester,
  ) async {
    Client? active = _FakeClient();
    await _pumpScreen(
      tester,
      activeClient: () => active,
      fetchDevices: _GatedFetchDevicesUseCase(),
    );
    await tester.pump();
    expect(find.byType(Scaffold), findsOneWidget);

    active = null;
    ProviderScope.containerOf(
      tester.element(find.byType(DevicesSettings)),
    ).invalidate(activeMatrixClientProvider);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(Scaffold), findsNothing);
  });
}
