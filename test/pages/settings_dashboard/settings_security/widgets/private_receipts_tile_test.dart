import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_item_builder.dart';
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

  Future<void> pumpTile(WidgetTester tester, {_FakeSource? account}) async {
    source = account ?? _FakeSource();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [privateReceiptsSourceProvider.overrideWithValue(source)],
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: const Scaffold(body: PrivateReceiptsTile()),
        ),
      ),
    );
  }

  Switch tile(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch));

  testWidgets('is off and locked until the value is known', (tester) async {
    await pumpTile(tester);

    expect(tile(tester).value, isFalse);
    expect(tile(tester).onChanged, isNull);
  });

  testWidgets('is a settings row with an icon', (tester) async {
    await pumpTile(tester);

    expect(find.byType(SettingsItemBuilder), findsOneWidget);
    expect(find.byIcon(Icons.done_all), findsOneWidget);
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

    await tester.tap(find.byType(Switch));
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

  testWidgets('a saved value stays shown when its echo never arrives', (
    tester,
  ) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();

    await tester.tap(find.byType(Switch));
    source.saving.complete();
    await tester.pump();

    expect(tile(tester).value, isTrue);
    expect(tile(tester).onChanged, isNotNull);
  });

  testWidgets('after an account switch it is locked until the new account '
      'value arrives', (tester) async {
    await pumpTile(tester);
    source.values.add(true);
    await tester.pump();

    await pumpTile(tester, account: _FakeSource());
    await tester.pump();

    expect(tile(tester).value, isFalse);
    expect(tile(tester).onChanged, isNull);

    source.values.add(false);
    await tester.pumpAndSettle();
    expect(tile(tester).value, isFalse);
    expect(tile(tester).onChanged, isNotNull);
  });

  testWidgets('leaving the screen while saving is safe', (tester) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();
    await tester.tap(find.byType(Switch));

    await tester.pumpWidget(const SizedBox.shrink());
    source.saving.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a failure after leaving the screen is silent', (tester) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();
    await tester.tap(find.byType(Switch));

    await tester.pumpWidget(const SizedBox.shrink());
    source.saving.completeError(const PrivateReceiptsSaveFailed());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save goes back and says so', (tester) async {
    await pumpTile(tester);
    source.values.add(false);
    await tester.pump();

    await tester.tap(find.byType(Switch));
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
