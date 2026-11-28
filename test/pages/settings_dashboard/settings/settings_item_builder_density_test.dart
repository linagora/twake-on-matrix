import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_item_builder.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';

void main() {
  Future<double> settingsItemHeight(
    WidgetTester tester, {
    required ChatListDensity density,
    double? height,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          displayPreferencesProvider.overrideWithValue(
            DisplayPreferencesState(density: density),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: ListView(
              children: [
                SettingsItemBuilder(
                  title: 'Notifications',
                  subtitle: 'Sounds, badges and previews',
                  leading: Icons.notifications_outlined,
                  height: height,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    return tester.getSize(find.byType(SettingsItemBuilder)).height;
  }

  group('Settings rows follow the list density', () {
    testWidgets('a comfortable row is 80 high', (tester) async {
      expect(
        await settingsItemHeight(tester, density: ChatListDensity.comfortable),
        80,
      );
    });

    testWidgets('a compact row is 56 high, shorter than comfortable', (
      tester,
    ) async {
      expect(
        await settingsItemHeight(tester, density: ChatListDensity.compact),
        56,
      );
    });

    testWidgets('an explicit height wins in comfortable density', (
      tester,
    ) async {
      expect(
        await settingsItemHeight(
          tester,
          density: ChatListDensity.comfortable,
          height: 120,
        ),
        120,
      );
    });

    testWidgets('an explicit height wins in compact density', (tester) async {
      expect(
        await settingsItemHeight(
          tester,
          density: ChatListDensity.compact,
          height: 120,
        ),
        120,
      );
    });
  });
}
