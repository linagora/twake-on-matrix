import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_source.provider.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/exceptions/gif_exception.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';
import 'package:twake_chat/pages/gif_picker/gif_picker_controller.dart';

class _PageRequest {
  _PageRequest(this.query, this.cursor, this.locale);

  final String? query;
  final String? cursor;
  final String locale;
  final answer = Completer<GifPage>();
}

class _FakeGifSource implements GifSource {
  final requests = <_PageRequest>[];

  Future<GifPage> _ask(String? query, String? cursor, String locale) {
    final request = _PageRequest(query, cursor, locale);
    requests.add(request);
    return request.answer.future;
  }

  @override
  Future<GifPage> trending({String? cursor, required String locale}) =>
      _ask(null, cursor, locale);

  @override
  Future<GifPage> search(
    String query, {
    String? cursor,
    required String locale,
  }) => _ask(query, cursor, locale);

  @override
  Future<String?> searchPlaceholder() async => 'Search KLIPY';

  @override
  Future<GifFile> fetchFile(String url) => throw UnimplementedError();
}

Gif _gif(String id) => Gif(
  id: id,
  title: id,
  previewUrl: 'https://proxy.example.com/$id.webp',
  url: 'https://proxy.example.com/$id.gif',
  width: 300,
  height: 200,
);

void main() {
  late _FakeGifSource source;
  late ProviderContainer container;
  final provider = gifPickerControllerProvider('fr');

  GifPickerController controller() => container.read(provider.notifier);

  ProviderContainer containerWith(GifSource? gifSource) {
    final created = ProviderContainer.test(
      overrides: [gifSourceProvider.overrideWithValue(gifSource)],
    );
    created.listen(provider, (_, _) {});
    return created;
  }

  setUp(() {
    source = _FakeGifSource();
    container = containerWith(source);
  });

  void withFakeTime(void Function(FakeAsync async) body) {
    fakeAsync((async) {
      container.dispose();
      source = _FakeGifSource();
      container = containerWith(source);
      body(async);
    });
  }

  test('opens on the trending GIFs in the language of the app', () async {
    expect(container.read(provider).isLoading, isTrue);
    expect(source.requests.single.query, isNull);
    expect(source.requests.single.locale, 'fr');

    source.requests.single.answer.complete(
      GifPage(results: [_gif('a')], next: 'p2'),
    );
    await pumpEventQueue();

    final state = container.read(provider);
    expect(state.gifs, [_gif('a')]);
    expect(state.next, 'p2');
    expect(state.isLoading, isFalse);
  });

  test('fails at once without a GIF service', () {
    container.dispose();
    final noSource = containerWith(null);

    expect(noSource.read(provider).hasFailed, isTrue);
    expect(noSource.read(provider).isLoading, isFalse);
  });

  test('searches the trimmed text once typing pauses', () {
    withFakeTime((async) {
      controller().onQueryChanged('ca');
      async.elapse(const Duration(milliseconds: 200));
      controller().onQueryChanged(' cat ');
      async.elapse(const Duration(milliseconds: 299));
      expect(source.requests, hasLength(1));

      async.elapse(const Duration(milliseconds: 1));

      expect(source.requests, hasLength(2));
      expect(source.requests.last.query, 'cat');
      expect(container.read(provider).query, 'cat');
    });
  });

  test('goes back to trending when the search is cleared', () {
    withFakeTime((async) {
      controller().onQueryChanged('cat');
      async.elapse(const Duration(milliseconds: 300));
      controller().onQueryChanged('  ');
      async.elapse(const Duration(milliseconds: 300));

      expect(source.requests.map((r) => r.query), [null, 'cat', null]);
    });
  });

  test('does not search again for the same text', () {
    withFakeTime((async) {
      controller().onQueryChanged('cat');
      async.elapse(const Duration(milliseconds: 300));
      controller().onQueryChanged('cat ');
      async.elapse(const Duration(milliseconds: 300));

      expect(source.requests, hasLength(2));
    });
  });

  test('drops a page that answers after a newer search started', () {
    withFakeTime((async) {
      controller().onQueryChanged('cat');
      async.elapse(const Duration(milliseconds: 300));
      final trending = source.requests.first;
      final search = source.requests.last;

      search.answer.complete(GifPage(results: [_gif('cat')]));
      async.flushMicrotasks();
      trending.answer.complete(GifPage(results: [_gif('old')], next: 'p2'));
      async.flushMicrotasks();

      final state = container.read(provider);
      expect(state.gifs, [_gif('cat')]);
      expect(state.next, isNull);
      expect(state.isLoading, isFalse);
    });
  });

  test('drops a next page that answers after a new search started', () {
    withFakeTime((async) {
      source.requests.single.answer.complete(
        GifPage(results: [_gif('a')], next: 'p2'),
      );
      async.flushMicrotasks();
      controller().loadMore();
      final nextPage = source.requests.last;

      controller().onQueryChanged('cat');
      async.elapse(const Duration(milliseconds: 300));
      source.requests.last.answer.complete(GifPage(results: [_gif('cat')]));
      async.flushMicrotasks();
      nextPage.answer.complete(GifPage(results: [_gif('b')], next: 'p3'));
      async.flushMicrotasks();

      final state = container.read(provider);
      expect(state.gifs, [_gif('cat')]);
      expect(state.next, isNull);
    });
  });

  test('appends the next page without repeating a GIF', () async {
    source.requests.single.answer.complete(
      GifPage(results: [_gif('a'), _gif('b')], next: 'p2'),
    );
    await pumpEventQueue();

    controller().loadMore();
    controller().loadMore();
    expect(source.requests, hasLength(2));
    expect(source.requests.last.cursor, 'p2');

    source.requests.last.answer.complete(
      GifPage(results: [_gif('b'), _gif('c')]),
    );
    await pumpEventQueue();

    final state = container.read(provider);
    expect(state.gifs.map((gif) => gif.id), ['a', 'b', 'c']);
    expect(state.next, isNull);

    controller().loadMore();
    expect(source.requests, hasLength(2));
  });

  test('keeps the GIFs and stops paging when a page fails', () async {
    source.requests.single.answer.complete(
      GifPage(results: [_gif('a')], next: 'p2'),
    );
    await pumpEventQueue();

    controller().loadMore();
    source.requests.last.answer.completeError(const GifUnavailable());
    await pumpEventQueue();

    final state = container.read(provider);
    expect(state.gifs, [_gif('a')]);
    expect(state.hasFailed, isTrue);
    expect(state.isLoading, isFalse);

    controller().loadMore();
    expect(source.requests, hasLength(2));
  });

  test('a new search clears an earlier failure', () {
    withFakeTime((async) {
      source.requests.single.answer.completeError(const GifUnavailable());
      async.flushMicrotasks();
      expect(container.read(provider).hasFailed, isTrue);

      controller().onQueryChanged('cat');
      async.elapse(const Duration(milliseconds: 300));
      source.requests.last.answer.complete(GifPage(results: [_gif('cat')]));
      async.flushMicrotasks();

      expect(container.read(provider).hasFailed, isFalse);
      expect(container.read(provider).gifs, [_gif('cat')]);
    });
  });

  test('loads the trending GIFs again on a retry after they failed', () async {
    source.requests.single.answer.completeError(const GifUnavailable());
    await pumpEventQueue();

    controller().retry();
    expect(container.read(provider).hasFailed, isFalse);
    expect(source.requests.last.query, isNull);
    source.requests.last.answer.complete(GifPage(results: [_gif('a')]));
    await pumpEventQueue();

    expect(container.read(provider).gifs, [_gif('a')]);
  });

  test('searches the same text again after it failed', () {
    withFakeTime((async) {
      controller().onQueryChanged('cat');
      async.elapse(const Duration(milliseconds: 300));
      source.requests.last.answer.completeError(const GifUnavailable());
      async.flushMicrotasks();

      controller().onQueryChanged('cat');
      async.elapse(const Duration(milliseconds: 300));

      expect(source.requests, hasLength(3));
      expect(source.requests.last.query, 'cat');
    });
  });

  test('asks the failed next page again on a retry', () async {
    source.requests.single.answer.complete(
      GifPage(results: [_gif('a')], next: 'p2'),
    );
    await pumpEventQueue();
    controller().loadMore();
    source.requests.last.answer.completeError(const GifUnavailable());
    await pumpEventQueue();

    controller().retry();
    expect(source.requests.last.cursor, 'p2');
    source.requests.last.answer.complete(GifPage(results: [_gif('b')]));
    await pumpEventQueue();

    expect(container.read(provider).gifs, [_gif('a'), _gif('b')]);
  });

  test('ignores a page that answers after the picker closed', () async {
    final pending = source.requests.single;
    container.dispose();

    pending.answer.complete(GifPage(results: [_gif('a')]));
    await pumpEventQueue();
  });
}
