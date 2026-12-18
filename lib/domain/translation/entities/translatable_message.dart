import 'package:freezed_annotation/freezed_annotation.dart';

part 'translatable_message.freezed.dart';

enum MessageTextKind { text, emote, other }

@freezed
abstract class TranslatableMessage with _$TranslatableMessage {
  const TranslatableMessage._();

  const factory TranslatableMessage({
    required String eventId,
    required String text,
    required bool isOwn,
    required MessageTextKind kind,
  }) = _TranslatableMessage;

  bool get isTranslatable =>
      !isOwn && kind != MessageTextKind.other && text.trim().isNotEmpty;
}
