import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';
import 'package:twake_chat/widgets/offline_banner/offline_banner.dart';

const _noNetwork =
    'You are offline. The chat will update when the connection is back.';
const _noServer =
    'The server cannot be reached. The chat will update when it is back.';

void main() {
  late StreamController<ConnectionLoss> loss;

  setUp(() => loss = StreamController<ConnectionLoss>());
  tearDown(() => loss.close());

  Future<void> pumpBanner(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [connectionLossProvider.overrideWith((_) => loss.stream)],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: OfflineBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> emit(WidgetTester tester, ConnectionLoss value) async {
    loss.add(value);
    await tester.pumpAndSettle();
  }

  testWidgets('shows nothing before the connection is known', (tester) async {
    await pumpBanner(tester);

    expect(find.byType(LinagoraAlert), findsNothing);
  });

  testWidgets('shows nothing while connected', (tester) async {
    await pumpBanner(tester);
    await emit(tester, ConnectionLoss.none);

    expect(find.byType(LinagoraAlert), findsNothing);
  });

  testWidgets('says the device is offline without a network', (tester) async {
    await pumpBanner(tester);
    await emit(tester, ConnectionLoss.network);

    expect(find.text(_noNetwork), findsOneWidget);
    expect(
      tester.widget<LinagoraAlert>(find.byType(LinagoraAlert)).color,
      LinagoraAlertColor.warning,
    );
  });

  testWidgets('says the server cannot be reached', (tester) async {
    await pumpBanner(tester);
    await emit(tester, ConnectionLoss.server);

    expect(find.text(_noServer), findsOneWidget);
    expect(find.text(_noNetwork), findsNothing);
  });

  testWidgets('goes away when the connection is back', (tester) async {
    await pumpBanner(tester);
    await emit(tester, ConnectionLoss.network);
    await emit(tester, ConnectionLoss.none);

    expect(find.byType(LinagoraAlert), findsNothing);
  });
}
