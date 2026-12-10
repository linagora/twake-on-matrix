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

late _FakeSource _source;

Future<void> _pumpTile(WidgetTester tester, {_FakeSource? account}) async {
  _source = account ?? _FakeSource();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [privateReceiptsSourceProvider.overrideWithValue(_source)],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const Scaffold(body: PrivateReceiptsTile()),
      ),
    ),
  );
}

Switch _tile(WidgetTester tester) => tester.widget<Switch>(find.byType(Switch));

void main() {
  setUpAll(
    () => GetIt.instance.registerSingleton<ResponsiveUtils>(ResponsiveUtils()),
  );
  tearDownAll(GetIt.instance.reset);

  _rowShapeTests();
  _savingTests();
  _accountSwitchTests();
  _leavingTests();
}

void _rowShapeTests() {
  testWidgets('is off and locked until the value is known', (tester) async {
    await _pumpTile(tester);

    expect(_tile(tester).value, isFalse);
    expect(_tile(tester).onChanged, isNull);
  });

  testWidgets('is a settings row with an icon', (tester) async {
    await _pumpTile(tester);

    expect(find.byType(SettingsItemBuilder), findsOneWidget);
    expect(find.byIcon(Icons.done_all), findsOneWidget);
  });

  testWidgets('shows the stored value and its changes', (tester) async {
    await _pumpTile(tester);

    _source.values.add(true);
    await tester.pump();
    expect(_tile(tester).value, isTrue);

    _source.values.add(false);
    await tester.pump();
    expect(_tile(tester).value, isFalse);
  });
}

void _savingTests() {
  testWidgets('shows the wanted value and locks while saving', (tester) async {
    await _pumpTile(tester);
    _source.values.add(false);
    await tester.pump();

    await tester.tap(find.byType(Switch));
    await tester.pump();

    expect(_source.saves, [true]);
    expect(_tile(tester).value, isTrue);
    expect(_tile(tester).onChanged, isNull);

    _source.values.add(true);
    _source.saving.complete();
    await tester.pumpAndSettle();

    expect(_tile(tester).value, isTrue);
    expect(_tile(tester).onChanged, isNotNull);
  });

  testWidgets('a saved value stays shown when its echo never arrives', (
    tester,
  ) async {
    await _pumpTile(tester);
    _source.values.add(false);
    await tester.pump();

    await tester.tap(find.byType(Switch));
    _source.saving.complete();
    await tester.pump();

    expect(_tile(tester).value, isTrue);
    expect(_tile(tester).onChanged, isNotNull);
  });

  testWidgets('a failed save goes back and says so', (tester) async {
    await _pumpTile(tester);
    _source.values.add(false);
    await tester.pump();

    await tester.tap(find.byType(Switch));
    _source.saving.completeError(const PrivateReceiptsSaveFailed());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(_tile(tester).value, isFalse);
    expect(_tile(tester).onChanged, isNotNull);
    expect(
      find.text("Couldn't change private read receipts. Try again."),
      findsOneWidget,
    );
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}

void _accountSwitchTests() {
  testWidgets('after an account switch it is locked until the new account '
      'value arrives', (tester) async {
    await _pumpTile(tester);
    _source.values.add(true);
    await tester.pump();

    await _pumpTile(tester, account: _FakeSource());
    await tester.pump();

    expect(_tile(tester).value, isFalse);
    expect(_tile(tester).onChanged, isNull);

    _source.values.add(false);
    await tester.pumpAndSettle();
    expect(_tile(tester).value, isFalse);
    expect(_tile(tester).onChanged, isNotNull);
  });
}

void _leavingTests() {
  testWidgets('leaving the screen while saving is safe', (tester) async {
    await _pumpTile(tester);
    _source.values.add(false);
    await tester.pump();
    await tester.tap(find.byType(Switch));

    await tester.pumpWidget(const SizedBox.shrink());
    _source.saving.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a failure after leaving the screen is silent', (tester) async {
    await _pumpTile(tester);
    _source.values.add(false);
    await tester.pump();
    await tester.tap(find.byType(Switch));

    await tester.pumpWidget(const SizedBox.shrink());
    _source.saving.completeError(const PrivateReceiptsSaveFailed());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
