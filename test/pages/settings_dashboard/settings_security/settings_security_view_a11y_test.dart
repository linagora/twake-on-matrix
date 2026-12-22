import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/settings_security.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/settings_security_view.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

import '../../../providers/fake_active_account.dart';
import '../../../utils/accessible_name.dart';

const _recoveryKey = 'alpha bravo charlie delta';
const _publicKey = 'ZQXJKWVBNMLPRTYU';

class _Encryption extends Fake implements Encryption {}

class _Client extends Fake implements Client {
  @override
  Encryption? get encryption => _Encryption();

  @override
  String get fingerprintKey => _publicKey;
}

class _Source implements PrivateReceiptsSource {
  @override
  Stream<bool> watch() => Stream.value(false);

  @override
  Future<void> save({required bool enabled}) async {}
}

class _Controller extends Fake implements SettingsSecurityController {
  @override
  final ignoredUsersNotifier = ValueNotifier<List<String>>([]);

  @override
  final recoveryKeyFuture = Future<String?>.value(_recoveryKey);

  final copies = <String>[];

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_Controller';

  @override
  Future<void> copyRecoveryKey() async => copies.add('recovery');

  @override
  Future<void> copyPublicKey() async => copies.add('public');
}

late _Controller _controller;

Future<void> _pump(WidgetTester tester) async {
  _controller = _Controller();
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...activeAccountOverrides(_Client()),
        privateReceiptsSourceProvider.overrideWithValue(_Source()),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: SettingsSecurityView(_controller),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _allNames() =>
    focusableNodes((_) => true).evaluate().map(accessibleName).join(' | ');

void main() {
  setUpAll(
    () => GetIt.instance.registerSingleton<ResponsiveUtils>(ResponsiveUtils()),
  );
  tearDownAll(GetIt.instance.reset);

  _copyActionTests();
  _keyMaterialTests();
  _screenTests();
}

void _copyActionTests() {
  testWidgets('copying the recovery key is one named action', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final copy = byAccessibleName('Copy recovery key');
    expect(copy, findsOneWidget);
    expect(isActivatableButton(copy.evaluate().single), isTrue);

    tester.semantics.tap(copy);
    await tester.pump();
    expect(_controller.copies, ['recovery']);
    handle.dispose();
  });

  testWidgets('copying the public key is one named action', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final copy = byAccessibleName('Copy public key');
    expect(copy, findsOneWidget);
    expect(isActivatableButton(copy.evaluate().single), isTrue);

    tester.semantics.tap(copy);
    await tester.pump();
    expect(_controller.copies, ['public']);
    handle.dispose();
  });
}

void _keyMaterialTests() {
  testWidgets('the recovery key is neither read nor spelled as bullets', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final names = _allNames();
    expect(names, isNot(contains('alpha')));
    expect(names, isNot(contains('•')));
    handle.dispose();
  });

  testWidgets('the public key fingerprint is read in groups of four', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    expect(_allNames(), contains('ZQXJ KWVB NMLP RTYU'));
    handle.dispose();
  });

  for (final label in ['Copy recovery key', 'Copy public key']) {
    testWidgets('$label is a 24 dp button, as before it was named', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);

      final rect = byAccessibleName(label).evaluate().single.rect;
      expect(rect.size, const Size(24, 24));
      final button = find.ancestor(
        of: find.byIcon(Icons.content_copy),
        matching: find.byType(TwakeIconButton),
      );
      expect(button, findsExactly(2));
      handle.dispose();
    });
  }
}

void _screenTests() {
  testWidgets('the private receipts setting is one switch carrying its name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final toggles = focusableNodes(
      (node) =>
          node.getSemanticsData().flagsCollection.isToggled != Tristate.none,
    );
    expect(toggles, findsOneWidget);
    expect(
      accessibleName(toggles.evaluate().single),
      contains('Private read receipts'),
    );
    handle.dispose();
  });

  testWidgets('every tap target of the screen has a name', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
