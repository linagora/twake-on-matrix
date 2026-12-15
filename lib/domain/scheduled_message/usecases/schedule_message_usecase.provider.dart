import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/schedule_message_usecase.dart';

part 'schedule_message_usecase.provider.g.dart';

@riverpod
ScheduleMessageUseCase scheduleMessageUseCase(Ref ref) =>
    ScheduleMessageUseCase(
      source: ref.watch(scheduledMessageSourceProvider),
      policy: ref.watch(scheduledTextPolicyProvider),
    );
