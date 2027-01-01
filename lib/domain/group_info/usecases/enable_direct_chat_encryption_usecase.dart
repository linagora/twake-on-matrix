import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_group_encryption_usecase.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

final class EnableDirectChatEncryptionUseCase {
  const EnableDirectChatEncryptionUseCase({
    required EnableGroupEncryptionUseCase enableEncryption,
    required GroupInfoRepository repository,
    required ScheduledMessageSource scheduledMessages,
  }) : _enableEncryption = enableEncryption,
       _repository = repository,
       _scheduledMessages = scheduledMessages;

  final EnableGroupEncryptionUseCase _enableEncryption;
  final GroupInfoRepository _repository;
  final ScheduledMessageSource _scheduledMessages;

  Future<void> execute(String roomId) async {
    if (_repository.isEncrypted(roomId)) return;
    try {
      await _refuseIfMessagesAreScheduled(roomId);
      if (_repository.isEncrypted(roomId)) return;
      await _enableEncryption.execute(roomId);
    } on GroupInfoException {
      if (!_repository.isEncrypted(roomId)) rethrow;
    }
  }

  Future<void> _refuseIfMessagesAreScheduled(String roomId) async {
    try {
      if (!await _scheduledMessages.isSupported()) return;
      final messages = await _scheduledMessages.list(roomId);
      if (messages.isNotEmpty) throw const PendingScheduledMessagesException();
    } on ScheduledMessageException catch (e, s) {
      Error.throwWithStackTrace(EnableGroupEncryptionException(e), s);
    }
  }
}
