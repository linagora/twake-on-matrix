import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_datasource_impl.dart';
import 'package:twake_chat/domain/shared_chats/sources/shared_chats_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'shared_chats_datasource_impl.provider.g.dart';

@riverpod
SharedChatsSource sharedChatsSource(Ref ref) =>
    SharedChatsDatasourceImpl(ref.watch(activeMatrixClientProvider), Random());
