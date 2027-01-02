import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.dart';

/// Answers each request when the test says so.
class _HeldServer implements HttpClientAdapter {
  final answers = <Completer<String>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final answer = Completer<String>();
    answers.add(answer);
    return ResponseBody.fromString(await answer.future, 200);
  }

  @override
  void close({bool force = false}) {}
}

class _Cached {
  _Cached() {
    dio = Dio(BaseOptions(baseUrl: 'https://tom.a'))
      ..httpClientAdapter = server
      ..interceptors.add(
        MatrixDioCacheInterceptor(options: _options)
          ..addUriSupportsCache(['/user_info']),
      );
  }

  final server = _HeldServer();
  late final Dio dio;
  final _options = CacheOptions(
    store: MemCacheStore(),
    policy: CachePolicy.forceCache,
  );

  Future<String?> read() async => (await dio.get<String>('/user_info')).data;

  Future<String?> refresh() async => (await dio.get<String>(
    '/user_info',
    options: _options
        .copyWith(policy: CachePolicy.refreshForceCache)
        .toOptions(),
  )).data;
}

void main() {
  late _Cached cached;

  setUp(() => cached = _Cached());

  test('a late answer does not replace a newer cached one', () async {
    final older = cached.refresh();
    final newer = cached.refresh();
    await pumpEventQueue();
    cached.server.answers[1].complete('new');
    await newer;
    cached.server.answers[0].complete('old');

    expect(await older, 'old');
    expect(await cached.read(), 'new');
  });

  test('answers in order leave the last one in the cache', () async {
    final older = cached.refresh();
    final newer = cached.refresh();
    await pumpEventQueue();
    cached.server.answers[0].complete('old');
    await older;
    cached.server.answers[1].complete('new');
    await newer;

    expect(await cached.read(), 'new');
  });

  test('a read from the cache does not make a refresh late', () async {
    final first = cached.refresh();
    await pumpEventQueue();
    cached.server.answers[0].complete('old');
    await first;
    final refresh = cached.refresh();
    await pumpEventQueue();
    expect(await cached.read(), 'old');
    cached.server.answers[1].complete('new');
    await refresh;

    expect(await cached.read(), 'new');
  });
}
