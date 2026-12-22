import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/domain/usecase/room/set_permission_level_interactor.dart';
import 'package:twake_chat/pages/chat_details/exceptions/exceptions.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'fake_group.dart';

const _keyboardHeight = 336.0;

void main() {
  late FakePermissionLevelInteractor interactor;

  setUp(() {
    interactor = FakePermissionLevelInteractor();
    GetIt.instance
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<SetPermissionLevelInteractor>(interactor);
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> pumpExceptions(
    WidgetTester tester, {
    Size size = const Size(402, 874),
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpGroupPage(tester, Exceptions(room: FakeGroup()));
  }

  Future<void> tapRole(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pump();
  }

  Future<void> pickLastRole(WidgetTester tester) async {
    final choice = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Read only'),
    );
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(interactor.levels, [DefaultPowerLevelMember.guest.powerLevel]);
  }

  testWidgets('the search field is not focused on open', (tester) async {
    await pumpExceptions(tester);

    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a row grows with large text', (tester) async {
    await pumpExceptions(tester, textScale: 1.8);

    await tapRole(tester);
    await tester.pumpAndSettle();

    final row = find.ancestor(
      of: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Admin'),
      ),
      matching: find.byType(Row),
    );
    expect(tester.getSize(row).height, greaterThan(36));
  });

  for (final (name, size, textScale) in [
    ('on a phone', const Size(402, 874), 1.0),
    ('on a short screen', const Size(320, 568), 1.0),
    ('with large text', const Size(402, 874), 1.8),
    ('on a short screen with large text', const Size(320, 568), 1.8),
  ]) {
    testWidgets('the sheet lays out $name', (tester) async {
      await pumpExceptions(tester, size: size, textScale: textScale);

      await tapRole(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await pickLastRole(tester);
    });

    testWidgets('the sheet lays out while the keyboard closes, $name', (
      tester,
    ) async {
      await pumpExceptions(tester, size: size, textScale: textScale);
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboardHeight);
      await tester.pumpAndSettle();

      await tapRole(tester);
      for (var inset = _keyboardHeight; inset >= 0; inset -= 28) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.takeException(), isNull, reason: 'inset $inset');
      }
      await tester.pumpAndSettle();

      await pickLastRole(tester);
    });
  }
}
