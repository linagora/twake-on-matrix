import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.provider.dart';

import 'fake_archived_rooms_source.dart';

List<Override> archivedRoomsOverrides(FakeArchivedRoomsSource source) => [
  archivedRoomsReaderProvider.overrideWithValue(source),
  archivedRoomsWatcherProvider.overrideWithValue(source),
  archivedRoomJoinerProvider.overrideWithValue(source),
  archivedRoomForgetterProvider.overrideWithValue(source),
];
