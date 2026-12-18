import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_source.provider.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/exceptions/gif_exception.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/gif_picker/widgets/gif_picker_sheet.dart';
import 'package:twake_chat/widgets/search/empty_search_widget.dart';

class _FakeGifSource implements GifSource {
  _FakeGifSource(this.trendingPage, {this.nextPage});

  final Future<GifPage> Function() trendingPage;
  final Future<GifPage> Function()? nextPage;

  @override
  Future<GifPage> trending({String? cursor, required String locale}) =>
      cursor != null && nextPage != null ? nextPage!() : trendingPage();

  @override
  Future<GifPage> search(
    String query, {
    String? cursor,
    required String locale,
  }) async => const GifPage(results: []);

  @override
  Future<String?> searchPlaceholder() async => 'Search KLIPY';

  @override
  Future<GifFile> fetchFile(String url) => throw UnimplementedError();
}

const _cat = Gif(
  id: 'cat',
  title: 'Cat',
  previewUrl: 'https://proxy.example.com/cat.webp',
  url: 'https://proxy.example.com/cat.gif',
  width: 300,
  height: 200,
);

Future<List<Gif?>> _openSheet(
  WidgetTester tester,
  GifSource source, {
  bool settle = true,
}) async {
  final picked = <Gif?>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [gifSourceProvider.overrideWithValue(source)],
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked.add(
                await GifPickerSheet.show(
                  context,
                  searchPlaceholder: 'Search KLIPY',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(seconds: 1));
  }
  return picked;
}

void main() {
  _loadingAndFailureTests();

  testWidgets('picking a GIF closes the sheet with it', (tester) async {
    final picked = await _openSheet(
      tester,
      _FakeGifSource(() async => const GifPage(results: [_cat])),
    );

    expect(find.text('Search KLIPY'), findsOneWidget);
    expect(find.bySemanticsLabel('Cat'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('gif_tile_cat')));
    await tester.pumpAndSettle();

    expect(picked, [_cat]);
    expect(find.byType(GifPickerSheet), findsNothing);
  });

  testWidgets('says when there is no GIF', (tester) async {
    await _openSheet(
      tester,
      _FakeGifSource(() async => const GifPage(results: [])),
    );

    expect(find.byType(EmptySearchWidget), findsOneWidget);
  });

  testWidgets('closing without a pick sends nothing', (tester) async {
    final picked = await _openSheet(
      tester,
      _FakeGifSource(() async => const GifPage(results: [_cat])),
    );

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(picked, [null]);
  });
}

void _loadingAndFailureTests() {
  testWidgets('says when GIFs are not available', (tester) async {
    await _openSheet(
      tester,
      _FakeGifSource(() async => throw const GifUnavailable()),
    );

    expect(find.text('GIFs are not available right now.'), findsOneWidget);
  });

  testWidgets('shows the trending GIFs after a retry', (tester) async {
    var calls = 0;
    await _openSheet(
      tester,
      _FakeGifSource(() async {
        calls++;
        if (calls == 1) throw const GifUnavailable();
        return const GifPage(results: [_cat]);
      }),
    );

    await tester.tap(find.byKey(const ValueKey('gif_retry')));
    await tester.pumpAndSettle();

    expect(find.text('GIFs are not available right now.'), findsNothing);
    expect(find.byKey(const ValueKey('gif_tile_cat')), findsOneWidget);
  });

  testWidgets('shows a progress bar and no empty state while loading', (
    tester,
  ) async {
    final page = Completer<GifPage>();
    await _openSheet(tester, _FakeGifSource(() => page.future), settle: false);

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(EmptySearchWidget), findsNothing);

    page.complete(const GifPage(results: [_cat]));
    await tester.pumpAndSettle();

    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('keeps the GIFs and offers a retry when the next page fails', (
    tester,
  ) async {
    final gifs = [for (var i = 0; i < 20; i++) _cat.copyWith(id: 'cat$i')];
    final source = _FakeGifSource(
      () async => GifPage(results: gifs, next: 'p2'),
      nextPage: () async => throw const GifUnavailable(),
    );
    await _openSheet(tester, source);

    await tester.drag(find.byType(GridView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('gif_tile_cat19')), findsOneWidget);
    expect(find.byKey(const ValueKey('gif_retry')), findsOneWidget);
  });
}
