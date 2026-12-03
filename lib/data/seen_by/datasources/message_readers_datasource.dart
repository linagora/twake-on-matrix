import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/domain/seen_by/entities/message_receipts.dart';
import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';

abstract interface class MessageReadersDatasource {
  Future<MessageReceipts> receiptsOf(
    SeenByMessage message, {
    List<String> loadedEventIdsNewestFirst = const [],
  });

  Future<List<MessageReader>> readersOf(
    String roomId,
    List<ReadReceipt> receipts,
  );
}
