import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages/datasources_impl/saved_messages_datasource.provider.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository_impl.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_message_items_repository.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

part 'saved_messages_repository.provider.g.dart';

@riverpod
SavedMessagesRepository savedMessagesRepository(Ref ref) =>
    SavedMessagesRepositoryImpl(ref.watch(savedMessagesDatasourceProvider));

@riverpod
SavedMessageItemsRepository savedMessageItemsRepository(Ref ref) =>
    SavedMessageItemsRepositoryImpl(
      ref.watch(savedMessageItemsDatasourceProvider),
    );
