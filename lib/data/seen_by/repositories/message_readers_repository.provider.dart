import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/seen_by/datasources_impl/message_readers_datasource.provider.dart';
import 'package:twake_chat/data/seen_by/repositories/message_readers_repository_impl.dart';
import 'package:twake_chat/domain/seen_by/repositories/message_readers_repository.dart';

part 'message_readers_repository.provider.g.dart';

@riverpod
MessageReadersRepository messageReadersRepository(Ref ref) =>
    MessageReadersRepositoryImpl(ref.watch(messageReadersDatasourceProvider));
