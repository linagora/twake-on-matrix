import 'dart:async';
import 'dart:io';

import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:twake_chat/data/network/recovering_hive_cache_store.dart';

const _boxName = 'failing_cache_box';
const _key = 'https://example.org/profile';
const _otherKey = 'https://example.org/other';

CacheResponse _response(String key) => CacheResponse(
  cacheControl: CacheControl(),
  content: [1, 2, 3],
  date: null,
  eTag: null,
  expires: null,
  headers: null,
  key: key,
  lastModified: null,
  maxStale: null,
  priority: CachePriority.normal,
  responseDate: DateTime.now(),
  url: key,
  requestDate: DateTime.now(),
);

Future<T> _ignoringZoneErrors<T>(Future<T> Function() body) {
  final done = Completer<T>();
  runZonedGuarded(
    () => body().then(done.complete, onError: done.completeError),
    (_, _) {},
  );
  return done.future;
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('failing_hive_cache');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<RecoveringHiveCacheStore> openStore() async {
    final store = RecoveringHiveCacheStore(hiveBoxName: _boxName);
    await store.clean(staleOnly: true);
    return store;
  }

  test('an entry that is not a response is a miss and the others are '
      'kept', () async {
    final store = await openStore();
    await store.set(_response(_otherKey));
    await store.close();
    final raw = await Hive.openBox<Object>(_boxName);
    await raw.put(_key, 'not a response');
    await raw.close();

    expect(await store.get(_key), isNull);
    expect((await store.get(_otherKey))?.key, _otherKey);
  });

  test('a file system error is a miss and keeps the file', () async {
    var store = await openStore();
    await store.set(_response(_otherKey));
    await Hive.close();
    final file = File('${dir.path}/$_boxName.hive');
    final aside = await file.rename('${file.path}.aside');
    final blocker = await Directory(file.path).create();

    final read = await _ignoringZoneErrors(
      () => RecoveringHiveCacheStore(hiveBoxName: _boxName).get(_otherKey),
    );
    expect(read, isNull);

    await Hive.close();
    await blocker.delete();
    await aside.rename(file.path);
    store = await openStore();
    expect((await store.get(_otherKey))?.key, _otherKey);
  });

  test('an entry stored under another key is a miss', () async {
    final store = await openStore();
    await Hive.lazyBox<CacheResponse>(_boxName).put(_key, _response(_otherKey));

    expect(await store.get(_key), isNull);
  });

  test('a cache that cannot be opened again reads as a miss', () async {
    await Hive.openBox<CacheResponse>(_boxName);
    final store = RecoveringHiveCacheStore(hiveBoxName: _boxName);

    expect(await store.get(_key), isNull);
  });
}
