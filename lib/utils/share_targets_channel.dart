import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/share_targets.dart';

class ShareTargetsChannel {
  static const _channel = MethodChannel('twake.chat/share_targets');

  static String? _published;

  static bool _clearFailed = false;

  static final _failedRemovals = <String>{};

  static int _latest = 0;

  @visibleForTesting
  static Future<String?> Function(ShareTarget, Iterable<Client>) avatarPathOf =
      _avatarPath;

  @visibleForTesting
  static void resetForTest() {
    _published = null;
    _latest++;
    _clearFailed = false;
    _failedRemovals.clear();
    avatarPathOf = _avatarPath;
  }

  static Future<void> publish(
    List<ShareTarget> targets,
    Iterable<Client> clients,
  ) async {
    final request = ++_latest;
    if (_clearFailed) {
      await _clearTargets();
      if (request != _latest) return;
    }
    if (!PlatformInfos.isAndroid) return;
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
      _published = null;
      final accepted = await _channel.invokeMethod<bool>('publish', entries);
      if (accepted == true && complete && request == _latest) {
        _published = key;
      }
    } catch (e, s) {
      Logs().e('Unable to publish the share targets', e, s);
    }
  }

  static Future<void> clear() async {
    _latest++;
    await _clearTargets();
  }

  static Future<void> _clearTargets() async {
    if (!PlatformInfos.isMobile) return;
    _published = null;
    try {
      await _channel.invokeMethod('clear');
      _clearFailed = false;
    } catch (e, s) {
      _clearFailed = true;
      Logs().e('Unable to clear the share targets', e, s);
    }
  }

  static Future<void> remove(List<String> ids) async {
    if (!PlatformInfos.isIOS) return;
    final pending = {..._failedRemovals, ...ids}.toList();
    if (pending.isEmpty) return;
    _failedRemovals.clear();
    try {
      await _channel.invokeMethod('remove', pending);
    } catch (e, s) {
      _failedRemovals.addAll(pending);
      Logs().e('Unable to remove share targets', e, s);
    }
  }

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
