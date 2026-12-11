import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/share_targets.dart';

/// The recent chats offered by the system share sheet. Android keeps them as
/// dynamic shortcuts; iOS offers them from the message intents the
/// notification extension donates, so `publish` and `clear` do nothing there.
class ShareTargetsChannel {
  static const _channel = MethodChannel('twake.chat/share_targets');

  static String? _published;

  static Future<void> publish(
    List<ShareTarget> targets,
    Iterable<Client> clients,
  ) async {
    if (!PlatformInfos.isAndroid) return;
    final key = targets.map((t) => '${shareTargetId(t)} ${t.name}').join('\n');
    if (key == _published) return;
    try {
      await _channel.invokeMethod('publish', [
        for (final target in targets)
          {
            'id': shareTargetId(target),
            'name': target.name,
            'avatarPath': await _avatarPath(target, clients),
          },
      ]);
      _published = key;
    } catch (e, s) {
      Logs().e('Unable to publish the share targets', e, s);
    }
  }

  static Future<void> clear() async {
    if (!PlatformInfos.isAndroid) return;
    _published = null;
    try {
      await _channel.invokeMethod('clear');
    } catch (e, s) {
      Logs().e('Unable to clear the share targets', e, s);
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
    final url = target.avatarUrl?.getThumbnail(client, width: 126, height: 126);
    if (url == null) return null;
    try {
      final File file = await DefaultCacheManager().getSingleFile(
        url.toString(),
      );
      return file.path;
    } catch (e, s) {
      Logs().e('Unable to get the avatar of ${target.roomId}', e, s);
      return null;
    }
  }
}
