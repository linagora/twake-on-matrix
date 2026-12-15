import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/cancel_scheduled_message_usecase.dart';

part 'cancel_scheduled_message_usecase.provider.g.dart';

@riverpod
CancelScheduledMessageUseCase cancelScheduledMessageUseCase(Ref ref) =>
    CancelScheduledMessageUseCase(
      source: ref.watch(scheduledMessageSourceProvider),
    );
