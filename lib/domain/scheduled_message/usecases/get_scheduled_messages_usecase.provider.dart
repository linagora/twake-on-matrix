import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/get_scheduled_messages_usecase.dart';

part 'get_scheduled_messages_usecase.provider.g.dart';

@riverpod
GetScheduledMessagesUseCase getScheduledMessagesUseCase(Ref ref) =>
    GetScheduledMessagesUseCase(
      source: ref.watch(scheduledMessageSourceProvider),
    );
