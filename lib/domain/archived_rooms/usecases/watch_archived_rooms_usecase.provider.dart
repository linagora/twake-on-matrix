import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.provider.dart';
import 'package:twake_chat/domain/archived_rooms/policy/archived_rooms_policy.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/watch_archived_rooms_usecase.dart';

part 'watch_archived_rooms_usecase.provider.g.dart';

@riverpod
WatchArchivedRoomsUseCase watchArchivedRoomsUseCase(Ref ref) =>
    WatchArchivedRoomsUseCase(
      ref.watch(archivedRoomsReaderProvider),
      ref.watch(archivedRoomsWatcherProvider),
      const ArchivedRoomsPolicy(),
    );
