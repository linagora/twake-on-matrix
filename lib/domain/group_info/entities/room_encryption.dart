import 'package:freezed_annotation/freezed_annotation.dart';

part 'room_encryption.freezed.dart';

@freezed
abstract class RoomEncryption with _$RoomEncryption {
  const factory RoomEncryption({
    required bool isEncrypted,
    required bool canEnable,
  }) = _RoomEncryption;
}
