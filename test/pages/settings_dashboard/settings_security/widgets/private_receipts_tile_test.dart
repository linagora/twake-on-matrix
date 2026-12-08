import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/providers/private_receipts_provider.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/widgets/private_receipts_tile.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

class _FakeSource implements PrivateReceiptsSource {
  final values = StreamController<bool>();
  final saves = <bool>[];
  Completer<void> saving = Completer();

  @override
  Stream<bool> watch() => values.stream;

  @override
  Future<void> save({required bool enabled}) {
    saves.add(enabled);
    return saving.future;
  }
}

void main() {
  late _FakeSource source;

  setUpAll(
    () => GetIt.instance.registerSingleton<ResponsiveUtils>(ResponsiveUtils()),
  );
  tearDownAll(GetIt.instance.reset);

  Future<void> pumpTile(WidgetTester tester) async {
    source = _FakeSource();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [privateReceiptsSourceProvider.overrideWithValue(source)],
        child: const MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: PrivateReceiptsTile()),
        ),
      ),
    );
  }

  SwitchListTile tile(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byType(SwitchListTile));

  testWidgets('is off and locked until the value is known', (tester) async {
    await pumpTile(tester);

    expect(tile(tester).value, isFalse);
    expect(tile(tester).onChanged, isNull);
  });

  testWidgets('shows the stored value and its changes', (tester) async {
    await pumpTile(tester);

    source.values.add(true);
    await tester.pump();
    expect(tile(tester).value, isTrue);

    source.values.add(false);
    await tester.pump();
    expect(tile(tester).value, isFalse);
  });

  testWidgets('shows the wanted value and locks while saving', (tester) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();

    expect(source.saves, [true]);
    expect(tile(tester).value, isTrue);
    expect(tile(tester).onChanged, isNull);

    source.values.add(true);
    source.saving.complete();
    await tester.pumpAndSettle();

    expect(tile(tester).value, isTrue);
    expect(tile(tester).onChanged, isNotNull);
  });

  testWidgets('leaving the screen while saving is safe', (tester) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();
    await tester.tap(find.byType(SwitchListTile));

    await tester.pumpWidget(const SizedBox.shrink());
    source.saving.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a failure after leaving the screen is silent', (tester) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();
    await tester.tap(find.byType(SwitchListTile));

    await tester.pumpWidget(const SizedBox.shrink());
    source.saving.completeError(const PrivateReceiptsSaveFailed());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  test('a finished save keeps the next account pending', () async {
    final first = _FakeSource();
    final second = _FakeSource();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [privateReceiptsSourceProvider.overrideWithValue(first)],
    );
    container.listen(privateReceiptsSavingProvider, (_, _) {});
    final saving = container
        .read(privateReceiptsSavingProvider.notifier)
        .save(enabled: true);
    container.updateOverrides([
      privateReceiptsSourceProvider.overrideWithValue(second),
    ]);
    await container.pump();
    unawaited(
      container
          .read(privateReceiptsSavingProvider.notifier)
          .save(enabled: true),
    );

    first.saving.complete();
    await saving;

    expect(container.read(privateReceiptsSavingProvider), isTrue);
  });

  test('another account does not show the pending choice', () async {
    final first = _FakeSource();
    final second = _FakeSource();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [privateReceiptsSourceProvider.overrideWithValue(first)],
    );
    container.listen(privateReceiptsSavingProvider, (_, _) {});
    unawaited(
      container
          .read(privateReceiptsSavingProvider.notifier)
          .save(enabled: true),
    );
    expect(container.read(privateReceiptsSavingProvider), isTrue);

    container.updateOverrides([
      privateReceiptsSourceProvider.overrideWithValue(second),
    ]);
    await container.pump();

    expect(container.read(privateReceiptsSavingProvider), isNull);
  });

  testWidgets('a failed save goes back and says so', (tester) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();

    await tester.tap(find.byType(SwitchListTile));
    source.saving.completeError(const PrivateReceiptsSaveFailed());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tile(tester).value, isFalse);
    expect(tile(tester).onChanged, isNotNull);
    expect(
      find.text("Couldn't change private read receipts. Try again."),
      findsOneWidget,
    );
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
