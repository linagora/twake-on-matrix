import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/datasources/own_presence_datasource.dart';
import 'package:twake_chat/data/presence/datasources_impl/own_presence_datasource_impl.dart';

part 'own_presence_datasource_impl.provider.g.dart';

@riverpod
OwnPresenceDatasource ownPresenceDatasource(Ref ref, Client client) =>
    OwnPresenceDatasourceImpl(client);
