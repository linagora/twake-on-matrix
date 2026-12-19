import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/domain/model/thread/thread_resolved.dart';
import 'package:twake_chat/data/datasource/new_group/new_group_datasource.dart';
import 'package:twake_chat/data/datasource_impl/spaces/space_relations.dart';
import 'package:twake_chat/data/scribe/datasources_impl/scribe_room_source_impl.dart';
import 'package:twake_chat/domain/exception/room/invite_user_exception.dart';
import 'package:twake_chat/domain/model/room/create_new_group_chat_request.dart';
import 'package:twake_chat/utils/power_level_manager.dart';

class NewGroupDatasourceImpl implements NewGroupDatasource {
  const NewGroupDatasourceImpl(this._client, {this.onForgotten});

  static const int _maxInviteRetries = 3;

  final Client? _client;
  final Future<void> Function(Client client, String roomId)? onForgotten;

  Client get _activeClient =>
      _client ?? (throw StateError('No active Matrix client'));

  @override
  Future<String> createGroup(CreateNewGroupChatRequest request) async {
    try {
      final parentId = request.parentSpaceId;
      if (parentId != null) _activeClient.ensureMayAddToSpace(parentId);
      final roomId = await _createGroupChat(request);
      if (parentId != null) {
        await _activeClient.listRoomInSpace(
          roomId,
          parentId,
          isSuggested: request.isSuggested,
          onForgotten: onForgotten,
        );
      }
      return roomId;
    } on Exception catch (exception, stackTrace) {
      Logs().e('NewGroupDatasourceImpl::createGroup', exception, stackTrace);
      rethrow;
    }
  }

  Future<String> _createGroupChat(CreateNewGroupChatRequest request) {
    final isPublic = request.isPublic;
    final enableEncryption = isPublic ? false : request.enableEncryption;
    final historyVisibility = enableEncryption == true
        ? HistoryVisibility.joined
        : HistoryVisibility.shared;
    final powerLevelManager = PowerLevelManager();
    return _activeClient.createGroupChat(
      groupName: request.groupName,
      enableEncryption: enableEncryption,
      preset: isPublic
          ? CreateRoomPreset.publicChat
          : CreateRoomPreset.privateChat,
      visibility: isPublic ? Visibility.public : null,
      federated: !isPublic || request.isServerAclEnabled,
      initialState: [
        if (request.parentSpaceId case final parentId?)
          ..._activeClient.spaceParentState(parentId, isPublic: isPublic),
        StateEvent(
          type: EventTypes.RoomAvatar,
          content: {'url': request.urlAvatar},
          stateKey: '',
        ),
        StateEvent(
          type: EventTypes.HistoryVisibility,
          content: {'history_visibility': historyVisibility.name},
          stateKey: '',
        ),
      ],
      powerLevelContentOverride: {
        'events': {
          ...powerLevelManager.getDefaultPowerLevelEventForMember(),
          // Every member may resolve a thread, as on the web.
          threadResolvedStateType: 0,
          ScribeRoomSourceImpl.scribeStateType: PowerLevel.defaultAdminLevel,
          AssistantConsentContent.consentType: 0,
        },
        'invite': powerLevelManager.getAdminPowerLevel(),
        'kick': powerLevelManager.getAdminPowerLevel(),
      },
    );
  }

  @override
  Future<void> inviteUser({
    required String roomId,
    required String userId,
  }) async {
    final client = _activeClient;
    for (var attempt = 1; ; attempt++) {
      final retryAfter = await _tryInvite(client, roomId, userId, attempt);
      if (retryAfter == null) return;
      if (retryAfter > Duration.zero) await Future.delayed(retryAfter);
    }
  }

  /// Returns null once invited, or the delay before the next attempt.
  Future<Duration?> _tryInvite(
    Client client,
    String roomId,
    String userId,
    int attempt,
  ) async {
    try {
      await client.inviteUser(roomId, userId);
      return null;
    } on MatrixException catch (exception, stackTrace) {
      Logs().e(
        'NewGroupDatasourceImpl::inviteUser: attempt $attempt/$_maxInviteRetries',
        exception,
        stackTrace,
      );
      if (exception.errcode != 'M_LIMIT_EXCEEDED' ||
          attempt >= _maxInviteRetries) {
        throw _toInviteUserException(userId, exception);
      }
      return Duration(milliseconds: exception.retryAfterMs ?? 0);
    } on Exception catch (exception, stackTrace) {
      Logs().e('NewGroupDatasourceImpl::inviteUser', exception, stackTrace);
      throw GenericInviteException(
        userId: userId,
        message: exception.toString(),
      );
    }
  }

  InviteUserException _toInviteUserException(
    String userId,
    MatrixException exception,
  ) {
    final message = exception.errorMessage;
    if (exception.errcode == 'M_BAD_STATE' &&
        message.contains('Cannot invite user who was banned')) {
      return UserBannedException(userId: userId, message: message);
    }
    return GenericInviteException(userId: userId, message: message);
  }
}
