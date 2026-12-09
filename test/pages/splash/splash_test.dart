import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/pages/splash/splash.dart';

// iOS cold start: the app opens on the splash. It used to hold the user there
// for a fixed 2 seconds, whatever the time the app needed. The splash now
// hands over to the app (route '/') at once.
void main() {
  testWidgets('the splash hands over to the app without a fixed pause', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/splash',
      routes: [
        GoRoute(path: '/splash', builder: (_, _) => const Splash()),
        GoRoute(path: '/', builder: (_, _) => const Text('the app')),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    // Well before the old 2 s pause. The pushed route needs one more frame
    // to leave its first, offstage, frame.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.text('the app'), findsOneWidget);
    // Whatever the splash still had pending must not outlive the test.
    await tester.pump(const Duration(seconds: 3));
  });
}
