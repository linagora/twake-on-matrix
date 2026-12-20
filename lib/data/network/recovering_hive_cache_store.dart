import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:dio_cache_interceptor_hive_store/dio_cache_interceptor_hive_store.dart';
import 'package:hive/hive.dart';
import 'package:matrix/matrix.dart';

/// HiveCacheStore runs `clean` from its constructor without awaiting it, and
/// dio_cache_interceptor calls `get` from an `async void` onRequest: a read
/// that throws there escapes every catch, and the request never completes. A
/// cache file left corrupt on the device would do that at every launch, so an
/// unreadable cache is emptied and requests go to the network.
class RecoveringHiveCacheStore extends HiveCacheStore {
  RecoveringHiveCacheStore({required super.hiveBoxName}) : super(null);

  @override
  Future<CacheResponse?> get(String key) =>
      _emptyIfUnreadable<CacheResponse?>(() => super.get(key));

  @override
  Future<void> clean({
    CachePriority priorityOrBelow = CachePriority.high,
    bool staleOnly = false,
  }) => _emptyIfUnreadable(
    () => super.clean(priorityOrBelow: priorityOrBelow, staleOnly: staleOnly),
  );

  // Emptied, not deleted from disk: the unawaited clean and the first
  // requests open the same box, and deleting its files under them throws.
  Future<T?> _emptyIfUnreadable<T>(Future<T> Function() read) async {
    try {
      return await read();
    } on HiveError catch (e, s) {
      Logs().w('[DioCache] The cache is unreadable, emptying it', e, s);
      final box = await Hive.openLazyBox<CacheResponse>(hiveBoxName);
      await box.clear();
      return null;
    }
  }
}
