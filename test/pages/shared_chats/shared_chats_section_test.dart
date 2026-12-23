import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/shared_chats/providers/shared_chats_provider.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section_style.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';

import 'shared_chat_fixture.dart';

const _bob = '@bob:example.org';

Stream<List<SharedChat>> _chatsNamed(List<String> names) => Stream.value([
  for (final (index, name) in names.indexed)
    sharedChatFixture(roomId: '!$index', name: name),
]);

void _expectReservedHeightFor(WidgetTester tester, int count) {
  final section = find.byType(SharedChatsSection);
  expect(
    tester.getSize(section).height,
    const SharedChatsSectionStyle().heightFor(tester.element(section), count),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  Stream<List<SharedChat>> Function()? chats,
  String? userId = _bob,
  ThemeData? theme,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('home')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedChatsProvider(
          _bob,
        ).overrideWith((ref) => chats?.call() ?? const Stream.empty()),
      ],
      child: MaterialApp.router(
        theme: theme,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  Navigator.of(tester.element(find.text('home'))).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: SingleChildScrollView(child: SharedChatsSection(userId: userId)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _themeTests() {
  for (final brightness in Brightness.values) {
    testWidgets('takes its colours from the ${brightness.name} theme', (
      tester,
    ) async {
      final colors = ColorScheme.fromSeed(
        seedColor: const Color(0xFF00897B),
        brightness: brightness,
      );

      await _pump(
        tester,
        chats: () => _chatsNamed(['Lunch']),
        theme: ThemeData(colorScheme: colors),
      );

      final card = tester.widget<Material>(
        find
            .ancestor(of: find.text('Lunch'), matching: find.byType(Material))
            .first,
      );
      expect(card.color, colors.surfaceContainerLowest);
      expect(
        (card.shape! as RoundedRectangleBorder).side.color,
        colors.outlineVariant,
      );
      expect(
        tester.widget<Text>(find.text('Chats in common')).style?.color,
        colors.onSurfaceVariant,
      );
      expect(
        tester.widget<Text>(find.text('Lunch')).style?.color,
        colors.onSurface,
      );
    });
  }
}

void main() {
  _themeTests();
  _contentTests();
  _openAndHideTests();
}

void _contentTests() {
  testWidgets('shows a row with avatar and name for each room', (tester) async {
    await _pump(tester, chats: () => _chatsNamed(['Team', 'Team']));

    expect(find.text('Chats in common'), findsOneWidget);
    expect(find.text('Team'), findsNWidgets(2));
    expect(find.byType(Avatar), findsNWidgets(2));
    _expectReservedHeightFor(tester, 2);
  });

  testWidgets(
    'keeps the heading and names whole at its reserved height with large text',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, chats: () => _chatsNamed(['Team', 'Team']));

      _expectReservedHeightFor(tester, 2);
      for (final text in ['Chats in common', 'Team']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(text).first,
        );
        expect(
          paragraph.textSize.height,
          lessThanOrEqualTo(paragraph.size.height),
        );
      }
    },
  );

  testWidgets('follows the list while the screen is open', (tester) async {
    final updates = StreamController<List<SharedChat>>();
    addTearDown(updates.close);
    await _pump(tester, chats: () => updates.stream);

    updates.add([sharedChatFixture(roomId: '!1', name: 'Team')]);
    await tester.pumpAndSettle();
    expect(find.text('Team'), findsOneWidget);

    updates.add([
      sharedChatFixture(roomId: '!1', name: 'Team'),
      sharedChatFixture(roomId: '!2', name: 'Friends'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Friends'), findsOneWidget);
    _expectReservedHeightFor(tester, 2);

    updates.add(const []);
    await tester.pumpAndSettle();
    expect(find.text('Chats in common'), findsNothing);
  });

  testWidgets('cuts a long name on one line', (tester) async {
    await _pump(tester, chats: () => _chatsNamed(['Very long name ' * 30]));

    final name = tester.widget<Text>(find.textContaining('Very long name'));

    expect(tester.takeException(), isNull);
    expect(name.maxLines, 1);
    expect(name.overflow, TextOverflow.ellipsis);
  });
}

void _openAndHideTests() {
  for (final (label, chats) in [
    ('with no match', () => Stream.value(<SharedChat>[])),
    ('while loading', () => const Stream<List<SharedChat>>.empty()),
    ('when the read fails', () => Stream<List<SharedChat>>.error(Exception())),
  ]) {
    testWidgets('is hidden $label', (tester) async {
      await _pump(tester, chats: chats);

      expect(find.text('Chats in common'), findsNothing);
      expect(tester.getSize(find.byType(SharedChatsSection)).height, 0);
    });
  }

  testWidgets('is hidden without a Matrix ID', (tester) async {
    await _pump(tester, userId: null, chats: () => _chatsNamed(['Team']));

    expect(find.text('Chats in common'), findsNothing);
  });
}
