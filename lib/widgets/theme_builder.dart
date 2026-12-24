import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, ThemeMode themeMode) builder;

  final String themeModeSettingsKey;

  final ThemeMode? initialThemeMode;

  static const defaultThemeModeSettingsKey = 'theme_mode';

  const ThemeBuilder({
    required this.builder,
    this.themeModeSettingsKey = defaultThemeModeSettingsKey,
    this.initialThemeMode,
    super.key,
  });

  static ThemeMode? storedThemeMode(
    SharedPreferences preferences, [
    String key = defaultThemeModeSettingsKey,
  ]) {
    final raw = preferences.getString(key);
    return ThemeMode.values.singleWhereOrNull((value) => value.name == raw);
  }

  @override
  State<ThemeBuilder> createState() => ThemeController();
}

class ThemeController extends State<ThemeBuilder> {
  SharedPreferences? _sharedPreferences;
  late ThemeMode? _themeMode = widget.initialThemeMode;

  ThemeMode get themeMode => _themeMode ?? ThemeMode.system;

  static ThemeController of(BuildContext context) =>
      Provider.of<ThemeController>(context, listen: false);

  static ThemeMode watchMode(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_ThemeModeScope>()
          ?.themeMode ??
      ThemeMode.system;

  void _loadData(_) async {
    final preferences = _sharedPreferences ??=
        await SharedPreferences.getInstance();

    final stored = ThemeBuilder.storedThemeMode(
      preferences,
      widget.themeModeSettingsKey,
    );

    setState(() => _themeMode = stored ?? _themeMode);
  }

  Future<void> setThemeMode(ThemeMode newThemeMode) async {
    final preferences = _sharedPreferences ??=
        await SharedPreferences.getInstance();
    await preferences.setString(widget.themeModeSettingsKey, newThemeMode.name);
    setState(() {
      _themeMode = newThemeMode;
    });
  }

  @override
  void initState() {
    WidgetsBinding.instance.addPostFrameCallback(_loadData);
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Provider(
      create: (_) => this,
      child: _ThemeModeScope(
        themeMode: themeMode,
        child: widget.builder(context, themeMode),
      ),
    );
  }
}

class _ThemeModeScope extends InheritedWidget {
  const _ThemeModeScope({required this.themeMode, required super.child});

  final ThemeMode themeMode;

  @override
  bool updateShouldNotify(_ThemeModeScope oldWidget) =>
      themeMode != oldWidget.themeMode;
}
