import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_attachment_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_intent_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/drive_save/drive_save_controller.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_notices.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/drive/support/fake_drive_save.dart';
import '../../../providers/fake_active_user_id.dart';

class _SignedInSession extends DriveSessionNotifier {
  @override
  DriveSession? build() => null;

  @override
  Future<DriveSession> obtain() async => driveSession('first');

  @override
  Future<DriveSession> renew() async => driveSession('renewed');
}

class DriveSaveHarness {
  DriveSaveHarness({this.moreOverrides = const [], this.hasNavigator = true}) {
    getIt.registerSingleton(ResponsiveUtils());
    addTearDown(getIt.reset);
  }

  final List<Override> moreOverrides;
  final bool hasNavigator;
  final attachments = FakeAttachmentSource();
  final intents = FakeFileIntentSource();
  final uploads = FakeUploadSource();
  final navigatorKey = GlobalKey<NavigatorState>();
  final isAppReplaced = ValueNotifier(false);

  late final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      followFakeActiveUserId(),
      driveSessionProvider.overrideWith(_SignedInSession.new),
      driveAttachmentSourceProvider.overrideWithValue(attachments),
      driveFileIntentSourceProvider.overrideWithValue(intents),
      driveUploadSourceProvider.overrideWithValue(uploads),
      ...moreOverrides,
    ],
  );

  DriveSaveController get controller =>
      container.read(driveSaveControllerProvider.notifier);

  void switchAccount() =>
      container.read(fakeActiveUserIdProvider.notifier).switchTo('@bob:b.org');

  Future<void> pump(WidgetTester tester, Widget body) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: hasNavigator ? navigatorKey : null,
        locale: const Locale('en'),
        localizationsDelegates: const [
          L10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: L10n.supportedLocales,
        builder: (_, child) => DriveSaveNotices(
          navigatorKey: navigatorKey,
          child: ValueListenableBuilder(
            valueListenable: isAppReplaced,
            builder: (_, isReplaced, _) =>
                isReplaced ? Overlay.wrap(child: const Scaffold()) : child!,
          ),
        ),
        home: Scaffold(body: body),
      ),
    ),
  );
}
