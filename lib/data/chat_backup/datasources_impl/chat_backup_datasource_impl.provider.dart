import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/chat_backup/datasources/chat_backup_datasource.dart';
import 'package:twake_chat/data/chat_backup/datasources_impl/chat_backup_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'chat_backup_datasource_impl.provider.g.dart';

@Riverpod(keepAlive: true)
ChatBackupDatasource chatBackupDatasource(Ref ref) =>
    ChatBackupDatasourceImpl(ref.watch(activeMatrixClientProvider));
