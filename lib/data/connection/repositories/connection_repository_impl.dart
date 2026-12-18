import 'package:twake_chat/data/connection/datasources/connection_datasource.dart';
import 'package:twake_chat/domain/connection/repositories/connection_repository.dart';

class ConnectionRepositoryImpl implements ConnectionRepository {
  const ConnectionRepositoryImpl(this._datasource);

  final ConnectionDatasource _datasource;

  @override
  Stream<bool> watchNetworkAvailable() => _datasource.watchNetworkAvailable();

  @override
  Stream<bool> watchServerReachable() => _datasource.watchServerReachable();
}
