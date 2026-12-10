import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';

part 'scheduled_text_policy.provider.g.dart';

@riverpod
ScheduledTextPolicy scheduledTextPolicy(Ref ref) => const ScheduledTextPolicy(
  MessageSplitter(maxLength: AppConfig.maxMessageLength),
);
