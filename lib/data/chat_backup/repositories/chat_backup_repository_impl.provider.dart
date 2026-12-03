import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/chat_backup/datasources_impl/chat_backup_datasource_impl.provider.dart';
import 'package:twake_chat/data/chat_backup/repositories/chat_backup_repository_impl.dart';
import 'package:twake_chat/domain/chat_backup/repositories/chat_backup_repository.dart';

part 'chat_backup_repository_impl.provider.g.dart';

@Riverpod(keepAlive: true)
ChatBackupRepository chatBackupRepository(Ref ref) =>
    ChatBackupRepositoryImpl(ref.watch(chatBackupDatasourceProvider));
