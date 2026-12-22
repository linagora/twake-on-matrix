import 'dart:io';
import 'package:twake_chat/utils/url_launcher.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:matrix/matrix.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../config/app_config.dart';

abstract class PlatformInfos {
  @visibleForTesting
  static bool isTestingForLinux = false;

  static bool get isLinux => isTestingForLinux || Platform.isLinux;

  static bool get isWindows => Platform.isWindows;

  static bool get isMacOS => Platform.isMacOS;

  @visibleForTesting
  static bool isTestingForIOS = false;

  static bool get isIOS => isTestingForIOS || Platform.isIOS;

  @visibleForTesting
  static bool isTestingForAndroid = false;

  static bool get isAndroid => isTestingForAndroid || Platform.isAndroid;

  static bool get isCupertinoStyle => isIOS || isMacOS;

  static bool get isMobile => isAndroid || isIOS;

  /// For desktops which don't support ChachedNetworkImage yet
  static bool get isBetaDesktop => isWindows || isLinux;

  static bool get isDesktop => isLinux || isWindows || isMacOS;

  static bool get usesTouchscreen => !isMobile;

  static bool get platformCanRecord => (isMobile || isMacOS);

  static bool get isDesktopNonSafari => !PlatformInfos.isMobile;

  static String get clientName =>
      '${AppConfig.applicationName} ${Platform.operatingSystem} ${kReleaseMode ? '' : 'Debug'}';

  static Future<String> getVersion() async {
    var version = 'Unknown';
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    return version;
  }

  static void showAboutDialogFullScreen() async {
    final version = await PlatformInfos.getVersion();
    final twakeContext = TwakeApp.routerKey.currentContext;
    if (twakeContext == null) {
      Logs().e(
        'PlatformInfos()::showAboutDialogFullScreen - Twake context is null',
      );
      return;
    }
    showAboutDialog(
      context: twakeContext,
      useRootNavigator: false,
      children: [
        Text('Version: $version'),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton(
            onPressed: () => UrlLauncher(
              twakeContext,
              url: AppConfig.sourceCodeUrl,
            ).openUrlInAppBrowser(),
            child: Text(L10n.of(twakeContext)!.sourceCode),
          ),
        ),
        OutlinedButton(
          onPressed: () {
            Navigator.of(twakeContext).pop();
            const LogsRoute().push(twakeContext);
          },
          child: const Text('Logs'),
        ),
      ],
      applicationIcon: SvgPicture.asset(
        'assets/logo.svg',
        width: 56,
        height: 56,
        fit: BoxFit.fill,
      ),
      applicationName: AppConfig.applicationName,
    );
  }
}
