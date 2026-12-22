import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:dio_cache_interceptor_hive_store/dio_cache_interceptor_hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
// ignore: implementation_imports
import 'package:hive/src/crypto/crc32.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.dart';
import 'package:twake_chat/data/network/recovering_hive_cache_store.dart';

const _boxName = 'corrupt_cache_box';
const _path = '/profile';
const _key = 'https://example.org/profile';
const _hiveTypeIdOffset = 32;
const _cacheResponseTypeId = 93;
const _unknownTypeId = 116;
const _frameLengthBytes = 4;
const _unknownKeyType = 9;
const _brokenBoxName = 'broken_cache_box';
const _checksumLength = 4;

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

class _OkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString('{}', 200);

  @override
  void close({bool force = false}) {}
}

Future<void> _corruptBoxFile(Directory dir) async {
  final file = File('${dir.path}/$_boxName.hive');
  final bytes = await file.readAsBytes();
  const stored = _cacheResponseTypeId + _hiveTypeIdOffset;
  final checksumStart = bytes.length - _checksumLength;
  for (var i = _frameLengthBytes; i < checksumStart; i++) {
    if (bytes[i] == stored) bytes[i] = _unknownTypeId + _hiveTypeIdOffset;
  }
  final checksum = Crc32.compute(bytes, length: checksumStart);
  ByteData.sublistView(bytes).setUint32(checksumStart, checksum, Endian.little);
  await file.writeAsBytes(bytes);
}

Future<void> _makeKeyUndecodable(Directory dir) async {
  Hive.init(dir.path);
  final box = await Hive.openBox<String>(_brokenBoxName);
  await box.put(_key, 'value');
  await box.close();
  final file = File('${dir.path}/$_brokenBoxName.hive');
  final bytes = await file.readAsBytes();
  final checksumStart = bytes.length - _checksumLength;
  bytes[_frameLengthBytes] = _unknownKeyType;
  final checksum = Crc32.compute(bytes, length: checksumStart);
  ByteData.sublistView(bytes).setUint32(checksumStart, checksum, Endian.little);
  await file.writeAsBytes(bytes);
}

Map<String, Future<void> Function(Directory)> _unwritableCaches() => {
  'a box that cannot be opened': (dir) =>
      Directory('${dir.path}/$_brokenBoxName.hive').create(),
  'an undecodable box': _makeKeyUndecodable,
};

Future<T> _ignoringZoneErrors<T>(Future<T> Function() body) {
  final done = Completer<T>();
  runZonedGuarded(
    () => body().then(done.complete, onError: done.completeError),
    (_, _) {},
  );
  return done.future;
}

Future<Response<dynamic>> _get(CacheStore store) {
  final interceptor = MatrixDioCacheInterceptor(
    options: CacheOptions(store: store, policy: CachePolicy.forceCache),
  )..addUriSupportsCache([_path]);
  final dio = Dio(BaseOptions(baseUrl: 'https://example.org'))
    ..httpClientAdapter = _OkAdapter()
    ..interceptors.add(interceptor);
  return dio.get<dynamic>(_path).timeout(const Duration(seconds: 5));
}

void _cacheThatCannotBeWritten() {
  _unwritableCaches().forEach((state, breakCache) {
    group(state, () {
      late Directory dir;

      setUp(() async {
        dir = await Directory.systemTemp.createTemp('unwritable_hive_cache');
        await breakCache(dir);
        Hive.init(dir.path);
      });

      tearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });

      Future<T> withStore<T>(Future<T> Function(CacheStore) use) =>
          _ignoringZoneErrors(
            () => use(RecoveringHiveCacheStore(hiveBoxName: _brokenBoxName)),
          );

      test('storing a response completes', () async {
        await expectLater(
          withStore((store) => store.set(_response(_key))),
          completes,
        );
      });

      test('deleting a response completes', () async {
        await expectLater(withStore((store) => store.delete(_key)), completes);
      });

      test('a request completes with the server response', () async {
        final response = await withStore(_get);

        expect(response.statusCode, 200);
        expect(response.data, '{}');
      });
    });
  });
}

void main() {
  group('unreadable cache entries', _unreadableEntries);
  group('a cache that cannot be written', _cacheThatCannotBeWritten);
}

void _unreadableEntries() {
  late Directory dir;
  late HiveCacheStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('recovering_hive_cache');
    Hive.init(dir.path);
    store = RecoveringHiveCacheStore(hiveBoxName: _boxName);
    await store.set(_response(_key));
    await store.close();
    await _corruptBoxFile(dir);
    store = RecoveringHiveCacheStore(hiveBoxName: _boxName);
  });

  tearDown(() async {
    await store.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('an unreadable cache entry reads as a miss', () async {
    expect(await store.get(_key), isNull);
  });

  test('the cache is usable again after an unreadable read', () async {
    await store.get(_key);
    await store.set(_response(_key));

    expect((await store.get(_key))?.key, _key);
  });

  test('a request still completes when the cache is unreadable', () async {
    final response = await _get(store);

    expect(response.statusCode, 200);
  });

  test('deleting an unreadable cache entry completes', () async {
    await expectLater(store.delete(_key), completes);
  });
}
