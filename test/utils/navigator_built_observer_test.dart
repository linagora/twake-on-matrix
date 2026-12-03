import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/utils/navigator_built_observer.dart';

void main() {
  testWidgets('built_completesWithTheRouterNavigatorOnceItShows', (
    tester,
  ) async {
    // Arrange
    final observer = NavigatorBuiltObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    NavigatorState? built;
    observer.built.then((navigator) => built = navigator);
    final router = GoRouter(
      navigatorKey: navigatorKey,
      observers: [observer],
      routes: [GoRoute(path: '/', builder: (_, _) => const Text('chats'))],
    );
    addTearDown(router.dispose);
    await tester.pump();
    expect(built, isNull);

    // Act
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    // Assert
    expect(built, same(navigatorKey.currentState));
  });

  testWidgets('built_completesOnceOnly', (tester) async {
    // Arrange
    final observer = NavigatorBuiltObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        navigatorObservers: [observer],
        home: const Text('chats'),
      ),
    );

    // Act
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('room')),
    );
    await tester.pumpAndSettle();

    // Assert
    expect(await observer.built, same(navigatorKey.currentState));
  });
}
