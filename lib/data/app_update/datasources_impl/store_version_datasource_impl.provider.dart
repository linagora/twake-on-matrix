import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/app_update/datasources/store_version_datasource.dart';
import 'package:twake_chat/data/app_update/datasources_impl/store_version_datasource_impl.dart';

part 'store_version_datasource_impl.provider.g.dart';

/// Kept alive: it remembers the store page of the last lookup.
@Riverpod(keepAlive: true)
StoreVersionDatasource storeVersionDatasource(Ref ref) =>
    StoreVersionDatasourceImpl();
