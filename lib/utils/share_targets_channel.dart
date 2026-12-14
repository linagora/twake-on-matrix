import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/share_targets.dart';

/// The recent chats offered by the system share sheet. Android keeps them as
/// dynamic shortcuts; iOS offers them from the message intents the
/// notification extension donates, so `publish` does nothing there and
/// `clear` deletes the donations.
class ShareTargetsChannel {
  static const _channel = MethodChannel('twake.chat/share_targets');

  static String? _published;

  /// Counts the requests: a publication that is no longer the latest sends
  /// nothing and is not remembered.
  static int _latest = 0;

  @visibleForTesting
  static Future<String?> Function(ShareTarget, Iterable<Client>) avatarPathOf =
      _avatarPath;

  @visibleForTesting
  static void resetForTest() {
    _published = null;
    _latest++;
    avatarPathOf = _avatarPath;
  }

  static Future<void> publish(
    List<ShareTarget> targets,
    Iterable<Client> clients,
  ) async {
    if (!PlatformInfos.isAndroid) return;
    final request = ++_latest;
    final key = targets
        .map((t) => '${shareTargetId(t)} ${t.name} ${t.avatarUrl}')
        .join('\n');
    if (key == _published) return;
    try {
      var complete = true;
      final entries = <Map<String, String?>>[];
      for (final target in targets) {
        String? avatarPath;
        try {
          avatarPath = await avatarPathOf(target, clients);
        } catch (e, s) {
          // The icon of the app stands in; the next publish tries again.
          complete = false;
          Logs().e('Unable to get the avatar of ${target.roomId}', e, s);
        }
        entries.add({
          'id': shareTargetId(target),
          'name': target.name,
          'avatarPath': avatarPath,
        });
      }
      if (request != _latest) return;
      final accepted = await _channel.invokeMethod<bool>('publish', entries);
      if (accepted == true && complete && request == _latest) {
        _published = key;
      }
    } catch (e, s) {
      Logs().e('Unable to publish the share targets', e, s);
    }
  }

  static Future<void> clear() async {
    if (!PlatformInfos.isMobile) return;
    _latest++;
    _published = null;
    try {
      await _channel.invokeMethod('clear');
    } catch (e, s) {
      Logs().e('Unable to clear the share targets', e, s);
    }
  }

  /// Takes the chats the user left out of the share sheet of iOS, where
  /// nothing else does; Android drops them at the next [publish].
  static Future<void> remove(List<String> ids) async {
    if (!PlatformInfos.isIOS || ids.isEmpty) return;
    try {
      await _channel.invokeMethod('remove', ids);
    } catch (e, s) {
      Logs().e('Unable to remove share targets', e, s);
    }
  }

  /// The chat the user picked in the share sheet, handed over once.
  static Future<String?> takeShareTargetId() async {
    if (!PlatformInfos.isMobile) return null;
    try {
      return await _channel.invokeMethod<String>('takeShareTargetId');
    } catch (e, s) {
      Logs().e('Unable to read the share target', e, s);
      return null;
    }
  }

  static Future<String?> _avatarPath(
    ShareTarget target,
    Iterable<Client> clients,
  ) async {
    final client = clients.where((c) => c.userID == target.userId).firstOrNull;
    if (client == null) return null;
    final request = await avatarRequest(client, target.avatarUrl);
    if (request == null) return null;
    final File file = await DefaultCacheManager().getSingleFile(
      request.url.toString(),
      headers: request.headers,
    );
    return file.path;
  }

  /// The authenticated thumbnail of [avatar]: the token goes in a header, to
  /// the homeserver of [client] only (a content scanner may be elsewhere).
  @visibleForTesting
  static Future<({Uri url, Map<String, String> headers})?> avatarRequest(
    Client client,
    Uri? avatar,
  ) async {
    final url = await avatar?.getThumbnailUri(client, width: 126, height: 126);
    if (url == null || url.host.isEmpty) return null;
    final token = client.accessToken;
    return (
      url: url,
      headers: {
        if (token != null && url.origin == client.homeserver?.origin)
          HttpHeaders.authorizationHeader: 'Bearer $token',
      },
    );
  }
}
