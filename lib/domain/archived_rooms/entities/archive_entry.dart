import 'package:freezed_annotation/freezed_annotation.dart';

part 'archive_entry.freezed.dart';

@freezed
abstract class ArchiveEntry with _$ArchiveEntry {
  const ArchiveEntry._();

  const factory ArchiveEntry({
    required String roomId,
    @Default('') String name,
    @Default(false) bool isDirect,
    DateTime? leftAt,
    String? avatarUrl,
    ArchiveBan? ban,
    @Default(false) bool hasHistory,
  }) = _ArchiveEntry;

  String get displayName => name.isEmpty ? roomId : name;
}

@freezed
abstract class ArchiveBan with _$ArchiveBan {
  const factory ArchiveBan({String? by, String? reason}) = _ArchiveBan;
}
