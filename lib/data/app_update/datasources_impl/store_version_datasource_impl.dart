import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:twake_chat/data/app_update/datasources/store_version_datasource.dart';
import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:upgrader/upgrader.dart';
import 'package:url_launcher/url_launcher.dart';

const _playInstaller = 'com.android.vending';

// package_info_plus gives 'com.apple' for an App Store install, and
// 'com.apple.testflight' or 'com.apple.simulator' for the others. An iOS
// build run from Xcode has no receipt and reads as the App Store.
const _appStoreInstaller = 'com.apple';

class StoreVersionDatasourceImpl implements StoreVersionDatasource {
  String? _iosListingUrl;

  bool get _isMobileApp => !kIsWeb && PlatformInfos.isMobile;

  String get _country => PlatformDispatcher.instance.locale.countryCode ?? 'US';

  @override
  Future<InstalledApp> installedApp() async {
    if (!_isMobileApp) {
      return const InstalledApp(version: '', osVersion: '', isFromStore: false);
    }
    final package = await PackageInfo.fromPlatform();
    final device = DeviceInfoPlugin();
    final isAndroid = PlatformInfos.isAndroid;
    return InstalledApp(
      version: package.version,
      osVersion: isAndroid
          ? (await device.androidInfo).version.release
          : (await device.iosInfo).systemVersion,
      isFromStore:
          package.installerStore ==
          (isAndroid ? _playInstaller : _appStoreInstaller),
    );
  }

  @override
  Future<StoreRelease?> storeRelease() async {
    if (!_isMobileApp) return null;
    final id = (await PackageInfo.fromPlatform()).packageName;
    return PlatformInfos.isAndroid ? _playRelease(id) : _appStoreRelease(id);
  }

  Future<StoreRelease?> _playRelease(String id) async {
    final page = await PlayStoreSearchAPI().lookupById(
      id,
      country: _country,
      language: 'en',
    );
    final version = page == null ? null : PlayStoreSearchAPI().version(page);
    return version == null ? null : StoreRelease(version: version);
  }

  Future<StoreRelease?> _appStoreRelease(String id) async {
    final api = ITunesSearchAPI();
    final response = await api.lookupByBundleId(id, country: _country);
    final version = response == null ? null : api.version(response);
    if (response == null || version == null) return null;
    _iosListingUrl = api.trackViewUrl(response);
    // The lookup tells which OS the build needs; upgrader does not read it.
    final result = (response['results'] as List).first as Map;
    return StoreRelease(
      version: version,
      minimumOsVersion: result['minimumOsVersion'] as String?,
    );
  }

  /// No canLaunchUrl: it needs a <queries> entry on Android 11+ and says no
  /// otherwise. The store is the one that installed the app.
  @override
  Future<void> openStore() async {
    final url = PlatformInfos.isAndroid
        ? 'market://details?id=${(await PackageInfo.fromPlatform()).packageName}'
        : _iosListingUrl;
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}
