import 'package:freezed_annotation/freezed_annotation.dart';

part 'personal_contact.freezed.dart';

@freezed
abstract class PersonalContact with _$PersonalContact {
  static const int maxNameLength = 100;

  const factory PersonalContact({
    required String id,
    required String matrixId,
    required String displayName,
  }) = _PersonalContact;
}
