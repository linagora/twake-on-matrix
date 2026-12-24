import 'dart:async';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_lookup_ledger.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/domain/shared_chats/sources/shared_chats_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_room_list_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/deleted_chat_extension.dart';
import 'package:twake_chat/utils/stream_extension.dart';

final class SharedChatsDatasourceImpl implements SharedChatsSource {
  const SharedChatsDatasourceImpl(this._client, this._random);

  static const int _lookupBatch = 8;
  static const int _maxLookupAttempts = 3;
  static const Duration _lookupTimeout = Duration(seconds: 10);
  static const Duration _firstRetry = Duration(seconds: 2);
  static const Duration _maxRetryDelay = Duration(seconds: 30);
  static const Duration _confirmedTtl = Duration(minutes: 10);
  static const Duration _changesRate = Duration(seconds: 1);

  final Client? _client;
  final Random _random;

  @override
  Stream<List<SharedChat>> watchRoomsWith(String userId) {
    final client = _client;
    if (client == null || !_isSomeoneElse(client, userId)) {
      return Stream.value(const []);
    }
    final ledger = SharedChatsLookupLedger(_maxLookupAttempts, _confirmedTtl);
    StreamSubscription<List<SharedChat>>? subscription;
    final controller = StreamController<List<SharedChat>>();
    controller
      ..onListen = () {
        subscription = _watch(client, userId, ledger).listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
      }
      ..onCancel = () {
        ledger.dispose();
        final cancelling = subscription?.cancel();
        if (cancelling != null) {
          unawaited(_tolerated('cancel', () => cancelling));
        }
      };
    return controller.stream;
  }

  bool _isSomeoneElse(Client client, String userId) =>
      userId.isValidMatrixIdStrict() && userId != client.userID;

  Stream<List<SharedChat>> _watch(
    Client client,
    String userId,
    SharedChatsLookupLedger ledger,
  ) async* {
    await _tolerated(
      'accountData',
      () async => client.accountDataLoading?.timeout(_lookupTimeout),
    );
    await _tolerated(
      'rooms',
      () async => client.roomsLoading?.timeout(_lookupTimeout),
    );
    yield* _roomChanges(
      client,
      ledger,
    ).asyncExpand((_) => _read(client, userId, ledger));
  }

  Stream<void> _roomChanges(Client client, SharedChatsLookupLedger ledger) {
    final controller = StreamController<void>();
    StreamSubscription<bool>? syncSubscription;
    StreamSubscription<void>? retrySubscription;
    var changedWhilePaused = false;
    void changed() {
      if (controller.isPaused) {
        changedWhilePaused = true;
      } else {
        controller.add(null);
      }
    }

    controller
      ..onListen = () {
        changed();
        retrySubscription = ledger.retryDue.listen((_) => changed());
        syncSubscription = client.onSync.stream
            .where(
              (update) =>
                  (update.accountData?.isNotEmpty ?? false) ||
                  (update.rooms?.join?.isNotEmpty ?? false) ||
                  (update.rooms?.leave?.isNotEmpty ?? false),
            )
            .rateLimit(_changesRate)
            .listen((_) => changed());
      }
      ..onResume = () {
        if (!changedWhilePaused) return;
        changedWhilePaused = false;
        controller.add(null);
      }
      ..onCancel = () async {
        await retrySubscription?.cancel();
        await syncSubscription?.cancel();
      };
    return controller.stream;
  }

  Stream<List<SharedChat>> _read(
    Client client,
    String userId,
    SharedChatsLookupLedger ledger,
  ) async* {
    final directRoomIds = client.directChats.values
        .whereType<List<Object?>>()
        .expand((roomIds) => roomIds)
        .toSet();
    final chats = <Room, SharedChat>{};
    final unknown = <Room>[];
    for (final room in client.listedRooms) {
      if (room.membership != Membership.join ||
          directRoomIds.contains(room.id)) {
        continue;
      }
      await _tolerated('read', () async {
        final current = await _currentMember(room, userId, ledger);
        if (!current.isStored &&
            !room.participantListComplete &&
            ledger.shouldAsk(room)) {
          unknown.add(room);
        }
        await _update(chats, room, current.member);
      });
    }
    yield [...chats.values];
    for (final batch in unknown.slices(_lookupBatch)) {
      await Future.wait(
        batch.map(
          (room) => _tolerated('lookup', () async {
            if (!ledger.shouldAsk(room)) return;
            await _lookupMember(room, userId, ledger);
            await _update(chats, room, ledger.confirmed(room));
          }),
        ),
      );
      yield await _stillShared(chats, userId, ledger);
    }
  }

  Future<({User? member, bool isStored})> _currentMember(
    Room room,
    String userId,
    SharedChatsLookupLedger ledger,
  ) async {
    final read = await _tolerated(
      'localMember',
      () async => (member: await _storedMember(room, userId)),
    );
    final stored = read == null ? _memberInMemory(room, userId) : read.member;
    if (stored != null) return (member: stored, isStored: true);
    final isAbsent = read != null && room.participantListComplete;
    return (member: isAbsent ? null : ledger.confirmed(room), isStored: false);
  }

  Future<List<SharedChat>> _stillShared(
    Map<Room, SharedChat> chats,
    String userId,
    SharedChatsLookupLedger ledger,
  ) async => [
    for (final MapEntry(key: room, value: chat) in chats.entries)
      if ((await _currentMember(room, userId, ledger)).member?.membership ==
          Membership.join)
        chat,
  ];

  Future<void> _update(
    Map<Room, SharedChat> chats,
    Room room,
    User? member,
  ) async {
    final chat = member == null ? null : await _sharedChatOf(room, member);
    if (chat == null) {
      chats.remove(room);
    } else {
      chats[room] = chat;
    }
  }

  Future<T?> _tolerated<T>(String step, Future<T> Function() action) async {
    try {
      return await action();
    } on Exception catch (exception, stackTrace) {
      Logs().w(
        'SharedChatsDatasourceImpl::$step ${_reasonOf(exception)}',
        null,
        stackTrace,
      );
      return null;
    }
  }

  String _reasonOf(Exception exception) => switch (exception) {
    MatrixException(:final errcode) => errcode,
    TimeoutException() => 'timeout',
    _ => 'unexpected',
  };

  Future<void> _lookupMember(
    Room room,
    String userId,
    SharedChatsLookupLedger ledger,
  ) async {
    try {
      final content = await room.client
          .getRoomStateWithKey(room.id, EventTypes.RoomMember, userId)
          .timeout(_lookupTimeout);
      final membership = content.tryGet<String>('membership', TryGet.silent);
      if (membership == null) {
        ledger.resolve(room);
        return;
      }
      final member = User(
        userId,
        room: room,
        displayName: content.tryGet<String>('displayname', TryGet.silent),
        avatarUrl: content.tryGet<String>('avatar_url', TryGet.silent),
        membership: membership,
      );
      ledger.confirm(room, member);
    } on MatrixException catch (exception) {
      _settleLookupFailure(room, ledger, exception);
    } on Exception {
      ledger.fail(room, _backoff(ledger.failuresOf(room) + 1));
      rethrow;
    }
  }

  void _settleLookupFailure(
    Room room,
    SharedChatsLookupLedger ledger,
    MatrixException exception,
  ) {
    final error = exception.error;
    if (error == MatrixError.M_NOT_FOUND || error == MatrixError.M_FORBIDDEN) {
      ledger.resolve(room);
      return;
    }
    if (error == MatrixError.M_UNKNOWN_TOKEN) {
      if (!ledger.sessionRejected) {
        Logs().w('SharedChatsDatasourceImpl: the session was rejected');
      }
      ledger.rejectSession();
      return;
    }
    final retryIn =
        _retryAfter(exception) ?? _backoff(ledger.failuresOf(room) + 1);
    if (error == MatrixError.M_LIMIT_EXCEEDED) ledger.pause(retryIn);
    ledger.fail(room, retryIn);
    throw exception;
  }

  Duration? _retryAfter(MatrixException exception) {
    if (exception.error != MatrixError.M_LIMIT_EXCEEDED) return null;
    final seconds = int.tryParse(
      exception.response?.headers['retry-after']?.trim() ?? '',
    );
    final millis = exception.retryAfterMs;
    return seconds != null && seconds >= 0
        ? Duration(seconds: seconds)
        : millis == null || millis < 0
        ? null
        : Duration(milliseconds: millis);
  }

  Duration _backoff(int attempt) {
    final delay =
        _firstRetry * pow(2, attempt - 1) * (1 - _random.nextDouble() / 2);
    return delay > _maxRetryDelay ? _maxRetryDelay : delay;
  }

  User? _memberInMemory(Room room, String userId) =>
      room.getState(EventTypes.RoomMember, userId)?.asUser(room);

  Future<User?> _storedMember(Room room, String userId) async {
    final inMemory = _memberInMemory(room, userId);
    if (!room.partial && inMemory != null) return inMemory;
    return await room.client.database.getUser(userId, room) ?? inMemory;
  }

  Future<SharedChat?> _sharedChatOf(Room room, User member) async {
    if (member.membership != Membership.join) return null;
    final preview = await (await room.lastEventAvailableInPreview())
        .withoutDeleted();
    final lastMessage = preview is RoomPreviewFound ? preview.event : null;
    return SharedChat(
      roomId: room.id,
      name: room.getLocalizedDisplayname(),
      isNamed: room.name.isNotEmpty || room.canonicalAlias.isNotEmpty,
      avatar: room.avatar,
      personName: member.calcDisplayname(),
      memberCount:
          (room.summary.mJoinedMemberCount ?? 0) +
          (room.summary.mInvitedMemberCount ?? 0),
      hasMessage: preview is! RoomPreviewEmpty,
      lastActivity: lastMessage?.originServerTs ?? room.realLatestEventTime,
    );
  }
}
