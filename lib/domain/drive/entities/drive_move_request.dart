import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';

part 'drive_move_request.freezed.dart';

@freezed
abstract class DriveMoveRequest with _$DriveMoveRequest {
  const factory DriveMoveRequest({
    required DriveIntent intent,
    required List<String> fileIds,
  }) = _DriveMoveRequest;
}
