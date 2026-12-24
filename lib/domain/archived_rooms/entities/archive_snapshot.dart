import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';

part 'archive_snapshot.freezed.dart';

enum ServerArchiveStatus { loading, loaded, failed }

@freezed
abstract class ArchiveSnapshot with _$ArchiveSnapshot {
  const factory ArchiveSnapshot({
    required String? accountId,
    required List<ArchiveEntry> rooms,
    required ServerArchiveStatus serverArchive,
  }) = _ArchiveSnapshot;
}
