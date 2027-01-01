import 'dart:io';

import 'package:matrix/matrix.dart';
import 'package:rxdart/rxdart.dart';
import 'package:twake_chat/data/group_info/datasources/group_info_datasource.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/group_info/entities/room_encryption.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';
import 'package:twake_chat/event/twake_event_types.dart';

final class GroupInfoDatasourceImpl implements GroupInfoDatasource {
  const GroupInfoDatasourceImpl(this._client);

  final Client? _client;

  Client get _activeClient =>
      _client ?? (throw const NoActiveClientException());

  @override
  Future<Uri> uploadAvatar(AvatarUpload avatar) =>
      _guard('uploadAvatar', () async {
        final bytes = switch (avatar) {
          AvatarFromBytes(:final bytes) => bytes,
          AvatarFromFile(:final path) => await File(path).readAsBytes(),
        };
        return _activeClient.uploadContent(
          bytes,
          filename: avatar.name,
          contentType: avatar.mimeType,
        );
      });

  @override
  Future<void> setAvatar(String roomId, Uri? avatarUrl) => _guard(
    'setAvatar',
    () => _activeClient.setRoomStateWithKey(roomId, EventTypes.RoomAvatar, '', {
      'url': avatarUrl?.toString(),
    }),
  );

  @override
  Future<void> setName(String roomId, String name) => _guard(
    'setName',
    () => _activeClient.setRoomStateWithKey(roomId, EventTypes.RoomName, '', {
      'name': name,
    }),
  );

  @override
  Future<void> setTopic(String roomId, String topic) => _guard(
    'setTopic',
    () => _activeClient.setRoomStateWithKey(roomId, EventTypes.RoomTopic, '', {
      'topic': topic,
    }),
  );

  @override
  Future<void> enableEncryption(String roomId) =>
      _guard('enableEncryption', () async {
        final room = _activeClient.getRoomById(roomId);
        if (room == null) throw Exception('Unknown room $roomId');
        await room.enableEncryption();
      });

  @override
  bool isEncrypted(String roomId) =>
      _activeClient.getRoomById(roomId)?.encrypted ?? false;

  @override
  Stream<RoomEncryption> watchEncryption(String roomId) async* {
    final room = _activeClient.getRoomById(roomId);
    if (room == null) throw Exception('Unknown room $roomId');
    await room.postLoad();
    yield* room.client.onSync.stream
        .map((_) => _encryptionOf(room))
        .startWith(_encryptionOf(room))
        .distinct();
  }

  RoomEncryption _encryptionOf(Room room) => RoomEncryption(
    isEncrypted: room.encrypted,
    canEnable:
        !room.encrypted &&
        room.client.encryptionEnabled &&
        !room.isOpenToAnyone &&
        room.canChangeStateEvent(EventTypes.Encryption),
  );

  @override
  String? supportChatRoomId() {
    final content = _activeClient
        .accountData[TwakeEventTypes.supportChatCreatedEventType]
        ?.content;
    final roomId = content?[TwakeEventTypes.supportChatRoomIdKey];
    return roomId is String ? roomId : null;
  }

  static Future<T> _guard<T>(String method, Future<T> Function() call) async {
    try {
      return await call();
    } on Exception catch (e, s) {
      Logs().e('GroupInfoDatasourceImpl::$method failed', e, s);
      rethrow;
    }
  }
}
