import 'package:freezed_annotation/freezed_annotation.dart';

part 'call_person.freezed.dart';

/// Someone in the call of a room, from any of their devices.
@freezed
abstract class CallPerson with _$CallPerson {
  const factory CallPerson({
    required String userId,
    required String displayName,
    Uri? avatarUrl,
  }) = _CallPerson;
}
