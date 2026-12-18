import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/widgets/text_size/chosen_text_scaler.dart';
import 'package:twake_chat/widgets/text_size/chosen_text_size.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import '../../providers/fake_active_account.dart';

void main() {
  Future<(ProviderContainer, Element, Element)> pump(
    WidgetTester tester, {
    required TextSize stored,
    double systemScale = 1,
  }) async {
    SharedPreferences.setMockInitialValues({SettingKeys.textSize: stored.name});
    tester.platformDispatcher.textScaleFactorTestValue = systemScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: activeAccountOverrides(null),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Column(
            children: [
              ChosenTextSize(child: Text('inside')),
              Text('outside'),
            ],
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    return (
      container,
      tester.element(find.text('inside')),
      tester.element(find.text('outside')),
    );
  }

  testWidgets('medium leaves the system size as it is', (tester) async {
    final (_, inside, _) = await pump(
      tester,
      stored: TextSize.medium,
      systemScale: 1.3,
    );

    expect(MediaQuery.textScalerOf(inside), isNot(isA<ChosenTextScaler>()));
    expect(MediaQuery.textScalerOf(inside).scale(10), closeTo(13, 1e-9));
  });

  testWidgets('large scales what it wraps', (tester) async {
    final (_, inside, _) = await pump(tester, stored: TextSize.large);

    expect(MediaQuery.textScalerOf(inside).scale(17), closeTo(19.55, 1e-9));
  });

  testWidgets('a widget outside keeps the system size', (tester) async {
    final (_, _, outside) = await pump(tester, stored: TextSize.large);

    expect(MediaQuery.textScalerOf(outside).scale(17), closeTo(17, 1e-9));
  });

  testWidgets('a new choice shows at once', (tester) async {
    final (container, inside, _) = await pump(tester, stored: TextSize.large);

    container
        .read(displayPreferencesControllerProvider.notifier)
        .setTextSize(TextSize.small);
    await tester.pump();

    expect(MediaQuery.textScalerOf(inside).scale(10), closeTo(9, 1e-9));
  });
}
