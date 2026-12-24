import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:dio_cache_interceptor_hive_store/dio_cache_interceptor_hive_store.dart';
import 'package:hive/hive.dart';
import 'package:matrix/matrix.dart';

class RecoveringHiveCacheStore extends HiveCacheStore {
  RecoveringHiveCacheStore({required super.hiveBoxName}) : super(null);

  @override
  Future<CacheResponse?> get(String key) async {
    final response = await _nullIfUnreadable(() => super.get(key));
    return response?.key == key ? response : null;
  }

  @override
  Future<void> set(CacheResponse response) =>
      _nullIfUnreadable(() => super.set(response));

  @override
  Future<void> delete(String key, {bool staleOnly = false}) =>
      _nullIfUnreadable(() => super.delete(key, staleOnly: staleOnly));

  @override
  Future<void> clean({
    CachePriority priorityOrBelow = CachePriority.high,
    bool staleOnly = false,
  }) => _nullIfUnreadable(
    () => super.clean(priorityOrBelow: priorityOrBelow, staleOnly: staleOnly),
  );

  Future<T?> _nullIfUnreadable<T>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (e, s) {
      Logs().w('[DioCache] The cache is unreadable', e, s);
      if (e is HiveError) await _empty();
      return null;
    }
  }

  Future<void> _empty() async {
    try {
      final box = await Hive.openLazyBox<CacheResponse>(hiveBoxName);
      await box.clear();
    } catch (e, s) {
      Logs().w('[DioCache] The cache cannot be emptied', e, s);
    }
  }
}
