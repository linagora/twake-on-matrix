import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/pages/chat/chat_background.dart';
import 'package:twake_chat/pages/chat/chat_view_body_style.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../widgets/high_contrast/high_contrast_app.dart';

final _saved = File('assets/branding.png');

Widget _chat() =>
    Stack(children: [const ChatBackground(), ChatWallpaper(_saved)]);

/// The assets drawn as a pattern under the messages.
List<String> _patterns(WidgetTester tester) => [
  for (final container in tester.widgetList<Container>(
    find.descendant(
      of: find.byType(ChatBackground),
      matching: find.byType(Container),
    ),
  ))
    if (container.decoration case BoxDecoration(image: final image?))
      (image.image as AssetImage).assetName,
];

Color _plainColor(WidgetTester tester) => tester
    .widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(ChatBackground),
            matching: find.byType(ColoredBox),
          )
          .first,
    )
    .color;

final _wallpaper = find.descendant(
  of: find.byType(ChatWallpaper),
  matching: find.byType(Image),
);

void main() {
  setUpAll(HighContrastApp.registerResponsive);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('${mode.name}: plain in high contrast, as before once off', (
      tester,
    ) async {
      final app = HighContrastApp(tester);
      await app.start(
        stored: {
          ThemeBuilder.defaultThemeModeSettingsKey: mode.name,
          SettingKeys.wallpaper: _saved.path,
        },
        page: _chat(),
      );
      void expectDecorated() {
        expect(_wallpaper, findsOneWidget);
        expect(_patterns(tester), [
          ChatViewBodyStyle.imageBackground(app.context),
        ]);
        expect(
          _plainColor(tester),
          ChatViewBodyStyle.backgroundColorOf(app.context),
        );
      }

      expectDecorated();

      await app.choose(true);
      expect(_wallpaper, findsNothing);
      expect(_patterns(tester), isEmpty);
      expect(_plainColor(tester), app.theme.colorScheme.surface);

      await app.choose(false);
      expectDecorated();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SettingKeys.wallpaper), _saved.path);
    });
  }
}
