import 'package:freezed_annotation/freezed_annotation.dart';

part 'saved_message_ref.freezed.dart';

@freezed
abstract class SavedMessageRef with _$SavedMessageRef {
  const factory SavedMessageRef({
    required String roomId,
    required String eventId,
    required DateTime savedAt,
  }) = _SavedMessageRef;

  const SavedMessageRef._();

  bool isMessage({required String roomId, required String eventId}) =>
      this.roomId == roomId && this.eventId == eventId;
}
