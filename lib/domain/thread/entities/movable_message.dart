import 'package:freezed_annotation/freezed_annotation.dart';

part 'movable_message.freezed.dart';

enum MovableMessageTrait {
  own,
  sent,
  copyableType,
  redactable,
  postable,
  inThread,
  startsThread,
  quotesDeletedMessage,
}

@freezed
abstract class MovableMessage with _$MovableMessage {
  const factory MovableMessage({
    required String roomId,
    required String eventId,
    required String? quotedEventId,
    required Set<MovableMessageTrait> traits,
  }) = _MovableMessage;
}
