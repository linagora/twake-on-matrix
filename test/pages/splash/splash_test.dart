import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/pages/splash/splash.dart';

Future<String> _wordmarkAsset(
  WidgetTester tester,
  Brightness brightness,
) async {
  await tester.pumpWidget(
    Builder(
      builder: (context) => MaterialApp.router(
        theme: TwakeThemes.buildTheme(context, brightness),
        routerConfig: GoRouter(
          initialLocation: '/splash',
          routes: [
            GoRoute(path: '/splash', builder: (_, _) => const Splash()),
            GoRoute(path: '/', builder: (_, _) => const SizedBox()),
          ],
        ),
      ),
    ),
  );
  final image = tester.widget<Image>(find.byType(Image));
  return (image.image as AssetImage).assetName;
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('dark theme shows the light wordmark', (tester) async {
    expect(
      await _wordmarkAsset(tester, Brightness.dark),
      'assets/branding_dark.png',
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('light theme shows the dark wordmark', (tester) async {
    expect(
      await _wordmarkAsset(tester, Brightness.light),
      'assets/branding.png',
    );
    await tester.pump(const Duration(seconds: 3));
  });
}
