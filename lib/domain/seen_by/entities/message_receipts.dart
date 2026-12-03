import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';

part 'message_receipts.freezed.dart';

@freezed
abstract class MessageReceipts with _$MessageReceipts {
  const factory MessageReceipts({
    required List<ReadReceipt> receiptsInScope,
    required List<String> eventIdsNewestFirst,
    required Set<String> excludedUserIds,
  }) = _MessageReceipts;
}
