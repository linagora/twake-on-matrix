import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source_impl.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

part 'scheduled_message_source.provider.g.dart';

@riverpod
ScheduledMessageSource scheduledMessageSource(Ref ref) =>
    ScheduledMessageSourceImpl(ref.watch(matrixClientProvider));
