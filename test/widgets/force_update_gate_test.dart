import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/data/app_update/forced_store_update.provider.dart';
import 'package:twake_chat/data/app_update/store_update.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/force_update_gate.dart';

const _childKey = Key('app-child');

Future<void> _pump(
  WidgetTester tester,
  Future<StoreUpdate?> Function() result,
) async {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [forcedStoreUpdateProvider.overrideWith((ref) => result())],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: [
          L10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: LocalizationService.supportedLocales,
        home: ForceUpdateGate(child: SizedBox(key: _childKey)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

L10n _l10n(WidgetTester tester) =>
    L10n.of(tester.element(find.byType(ForceUpdateGate)))!;

void main() {
  testWidgets('no forced update: the app is shown, no update screen', (
    tester,
  ) async {
    await _pump(tester, () async => null);

    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('forced update: the app is replaced by the update screen', (
    tester,
  ) async {
    await _pump(
      tester,
      () async => StoreUpdate(version: '3.1.0', openStore: () async {}),
    );

    final l10n = _l10n(tester);
    expect(find.byKey(_childKey), findsNothing);
    expect(find.text(l10n.forceUpdateTitle), findsOneWidget);
    expect(find.text(l10n.forceUpdateMessage('3.1.0')), findsOneWidget);
    expect(find.text(l10n.forceUpdateButton), findsOneWidget);
  });

  testWidgets('the Update button opens the store once', (tester) async {
    var opened = 0;
    await _pump(
      tester,
      () async =>
          StoreUpdate(version: '3.1.0', openStore: () async => opened++),
    );

    await tester.tap(find.text(_l10n(tester).forceUpdateButton));
    await tester.pump();

    expect(opened, 1);
  });

  testWidgets('store check failing never blocks the app', (tester) async {
    await _pump(tester, () async => throw Exception('store unreachable'));

    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('store check still running does not hide the app', (
    tester,
  ) async {
    await _pump(tester, () => Completer<StoreUpdate?>().future);

    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('Android back does not reveal the app', (tester) async {
    await _pump(
      tester,
      () async => StoreUpdate(version: '3.1.0', openStore: () async {}),
    );

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.byKey(_childKey), findsNothing);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);
  });

  testWidgets('the store is checked again when the app resumes', (
    tester,
  ) async {
    var checks = 0;
    await _pump(tester, () async {
      checks++;
      return null;
    });
    expect(checks, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(checks, 2);
  });
}
