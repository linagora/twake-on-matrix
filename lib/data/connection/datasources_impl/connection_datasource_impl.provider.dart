import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/connection/datasources/connection_datasource.dart';
import 'package:twake_chat/data/connection/datasources_impl/connection_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/linux_connectivity.dart';

part 'connection_datasource_impl.provider.g.dart';

@riverpod
Connectivity connectivity(Ref ref) => createConnectivity();

@riverpod
ConnectionDatasource connectionDatasource(Ref ref) => ConnectionDatasourceImpl(
  ref.watch(activeMatrixClientProvider),
  ref.watch(connectivityProvider),
);
