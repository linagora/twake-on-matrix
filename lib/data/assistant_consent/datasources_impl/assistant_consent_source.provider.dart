import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source_impl.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.provider.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'assistant_consent_source.provider.g.dart';

@Riverpod(keepAlive: true)
RoomSendQueueService assistantConsentSaves(Ref ref) => RoomSendQueueService();

@riverpod
AssistantConsentSource assistantConsentSource(Ref ref) =>
    AssistantConsentSourceImpl(
      ref.watch(accountClientsProvider),
      saves: ref.watch(assistantConsentSavesProvider),
      reader: ref.watch(roomAssistantConsentReaderProvider),
    );
