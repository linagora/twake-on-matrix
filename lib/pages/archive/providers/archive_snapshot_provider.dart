import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_snapshot.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/watch_archived_rooms_usecase.provider.dart';

part 'archive_snapshot_provider.g.dart';

@riverpod
Stream<ArchiveSnapshot> archiveSnapshot(Ref ref) =>
    ref.watch(watchArchivedRoomsUseCaseProvider).execute();
