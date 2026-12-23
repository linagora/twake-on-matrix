import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

const _package = 'packages/linagora_design_flutter';

Future<void> loadAppFont() async {
  final loader = FontLoader('$_package/TwakeInter');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(
      rootBundle.load('$_package/assets/fonts/TwakeInter-$weight.ttf'),
    );
  }
  await loader.load();
}

ThemeData appTextTheme() => ThemeData(
  textTheme: LinagoraTextTheme.material(),
  extensions: [LinagoraTextThemeExtension.material()],
);
