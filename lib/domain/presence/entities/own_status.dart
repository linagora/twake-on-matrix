import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';

part 'own_status.freezed.dart';

@freezed
abstract class OwnStatus with _$OwnStatus {
  const factory OwnStatus({required StatusPreset preset, String? message}) =
      _OwnStatus;

  static const maxMessageLength = 60;
}

@freezed
sealed class OwnStatusPublishResult with _$OwnStatusPublishResult {
  const factory OwnStatusPublishResult.sent() = OwnStatusSent;

  const factory OwnStatusPublishResult.dropped() = OwnStatusDropped;
}
