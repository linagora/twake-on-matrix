import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/voice_message/datasources/voice_message_datasource.dart';
import 'package:twake_chat/data/voice_message/datasources_impl/voice_message_datasource_impl.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';

part 'voice_message_datasource.provider.g.dart';

@riverpod
VoiceMessageDatasource voiceMessageDatasource(Ref ref) {
  final client = ref.watch(matrixClientProvider);
  return VoiceMessageDatasourceImpl(
    client,
    threadUnread: ref.watch(threadUnreadStoreProvider(client)),
  );
}
