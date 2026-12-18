import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/reschedule_message_usecase.dart';

part 'reschedule_message_usecase.provider.g.dart';

@riverpod
RescheduleMessageUseCase rescheduleMessageUseCase(Ref ref) =>
    RescheduleMessageUseCase(
      source: ref.watch(scheduledMessageSourceProvider),
      policy: ref.watch(scheduledTextPolicyProvider),
    );
