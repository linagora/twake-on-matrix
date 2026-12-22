import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/widgets/private_receipts_tile.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../../utils/accessible_name.dart';

class _Source implements PrivateReceiptsSource {
  final values = StreamController<bool>();
  final saves = <bool>[];

  @override
  Stream<bool> watch() => values.stream;

  @override
  Future<void> save({required bool enabled}) async => saves.add(enabled);
}

late _Source _source;

Future<void> _pump(WidgetTester tester) async {
  _source = _Source();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [privateReceiptsSourceProvider.overrideWithValue(_source)],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const Scaffold(body: PrivateReceiptsTile()),
      ),
    ),
  );
}

SemanticsFinder get _toggles => focusableNodes(
  (node) => node.getSemanticsData().flagsCollection.isToggled != Tristate.none,
);

void main() {
  setUpAll(
    () => GetIt.instance.registerSingleton<ResponsiveUtils>(ResponsiveUtils()),
  );
  tearDownAll(GetIt.instance.reset);

  _knownStateTests();
  _interactionTests();
}

void _knownStateTests() {
  testWidgets('the receipts setting is one switch carrying the label and the '
      'state', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    _source.values.add(true);
    await tester.pump();

    expect(_toggles, findsOneWidget);
    final node = _toggles.evaluate().single;
    expect(accessibleName(node), contains('Private read receipts'));
    expect(node.getSemanticsData().flagsCollection.isToggled, Tristate.isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('the switch says it is off when receipts are not private', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    _source.values.add(false);
    await tester.pump();

    final node = _toggles.evaluate().single;
    expect(accessibleName(node), contains('Private read receipts'));
    expect(node.getSemanticsData().flagsCollection.isToggled, Tristate.isFalse);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });
}

void _interactionTests() {
  testWidgets('no tap target of the row is left without a name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    _source.values.add(false);
    await tester.pump();

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('activating the single switch node changes the setting', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    _source.values.add(false);
    await tester.pump();

    tester.semantics.tap(_toggles);
    await tester.pump();

    expect(_source.saves, [true]);
    handle.dispose();
  });

  testWidgets('before the setting is known the switch is announced disabled '
      'and offers no action', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    expect(_toggles, findsOneWidget);
    final node = _toggles.evaluate().single;
    expect(accessibleName(node), contains('Private read receipts'));
    expect(node.getSemanticsData().flagsCollection.isEnabled, Tristate.isFalse);
    expect(
      focusableNodes(
        (n) => n.getSemanticsData().hasAction(SemanticsAction.tap),
      ),
      findsNothing,
    );
    handle.dispose();
  });
}
