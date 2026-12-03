import 'package:twake_chat/data/seen_by/datasources/message_readers_datasource.dart';
import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/domain/seen_by/entities/message_receipts.dart';
import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';
import 'package:twake_chat/domain/seen_by/repositories/message_readers_repository.dart';

class MessageReadersRepositoryImpl implements MessageReadersRepository {
  const MessageReadersRepositoryImpl(this._datasource);

  final MessageReadersDatasource _datasource;

  @override
  Future<MessageReceipts> receiptsOf(
    SeenByMessage message, {
    List<String> loadedEventIdsNewestFirst = const [],
  }) => _datasource.receiptsOf(
    message,
    loadedEventIdsNewestFirst: loadedEventIdsNewestFirst,
  );

  @override
  Future<List<MessageReader>> readersOf(
    String roomId,
    List<ReadReceipt> receipts,
  ) => _datasource.readersOf(roomId, receipts);
}
