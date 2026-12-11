import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/app_update/store_update.dart';
import 'package:twake_chat/domain/app_update/forced_update.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:upgrader/upgrader.dart';

part 'forced_store_update.provider.g.dart';

@riverpod
Future<StoreUpdate?> forcedStoreUpdate(Ref ref) async {
  if (kIsWeb || !PlatformInfos.isMobile) return null;
  // A fresh instance per check: Upgrader memoizes initialize().
  final upgrader = Upgrader(checkOnResume: false, debugLogging: kDebugMode);
  try {
    await upgrader.initialize();
    final installed = upgrader.currentInstalledVersion;
    final store = upgrader.currentAppStoreVersion;
    if (installed == null ||
        store == null ||
        !isUpdateForced(installed: installed, store: store)) {
      return null;
    }
    return StoreUpdate(version: store, openStore: upgrader.sendUserToAppStore);
  } catch (e, s) {
    Logs().w('Store update check failed', e, s);
    return null;
  } finally {
    upgrader.dispose();
  }
}
