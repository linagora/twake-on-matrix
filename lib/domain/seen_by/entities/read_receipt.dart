import 'package:freezed_annotation/freezed_annotation.dart';

part 'read_receipt.freezed.dart';

@freezed
abstract class ReadReceipt with _$ReadReceipt {
  const factory ReadReceipt({
    required String userId,
    required String eventId,
    required DateTime readAt,
  }) = _ReadReceipt;
}
