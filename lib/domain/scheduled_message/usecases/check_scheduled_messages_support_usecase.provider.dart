import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/check_scheduled_messages_support_usecase.dart';

part 'check_scheduled_messages_support_usecase.provider.g.dart';

@riverpod
CheckScheduledMessagesSupportUseCase checkScheduledMessagesSupportUseCase(
  Ref ref,
) => CheckScheduledMessagesSupportUseCase(
  source: ref.watch(scheduledMessageSourceProvider),
);
