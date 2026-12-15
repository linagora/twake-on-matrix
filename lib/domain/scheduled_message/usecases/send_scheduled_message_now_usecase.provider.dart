import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/send_scheduled_message_now_usecase.dart';

part 'send_scheduled_message_now_usecase.provider.g.dart';

@riverpod
SendScheduledMessageNowUseCase sendScheduledMessageNowUseCase(Ref ref) =>
    SendScheduledMessageNowUseCase(
      source: ref.watch(scheduledMessageSourceProvider),
    );
