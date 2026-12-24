import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class PollTestApp extends StatelessWidget {
  const PollTestApp({
    super.key,
    required this.child,
    this.overrides = const [],
    this.theme,
  });

  final Widget child;
  final List<Override> overrides;
  final ThemeData? theme;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: theme,
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}
