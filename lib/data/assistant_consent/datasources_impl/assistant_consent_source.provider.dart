import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source_impl.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'assistant_consent_source.provider.g.dart';

@riverpod
AssistantConsentSource assistantConsentSource(Ref ref) =>
    AssistantConsentSourceImpl(ref.watch(accountClientsProvider));
