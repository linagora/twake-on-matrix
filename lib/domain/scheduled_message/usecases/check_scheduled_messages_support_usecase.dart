import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

class CheckScheduledMessagesSupportUseCase {
  const CheckScheduledMessagesSupportUseCase({
    required ScheduledMessageSource source,
  }) : _source = source;

  final ScheduledMessageSource _source;

  Future<bool> execute() => _source.isSupported();
}
