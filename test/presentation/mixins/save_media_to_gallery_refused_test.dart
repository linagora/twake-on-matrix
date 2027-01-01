import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gal/gal.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/mixins/save_file_to_twake_downloads_folder_mixin.dart';
import 'package:twake_chat/presentation/mixins/save_media_to_gallery_android_mixin.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../fake_client.dart';

class _GalleryRefusingFormat
    with
        SaveFileToTwakeAndroidDownloadsFolderMixin,
        SaveMediaToGalleryAndroidMixin {
  late Future<void> Function(Event event, BuildContext context) onDownloaded;

  @override
  Future<File> getCachedMediaFile(Event event) async =>
      File('/not-downloaded-yet/clip.avi');

  @override
  Future<void> handleWhenFileHaveNotDownloaded(
    Event event,
    BuildContext context, {
    Future<void> Function(Event event, BuildContext context)?
    handleDownloadFileDone,
  }) async => onDownloaded = handleDownloadFileDone!;

  @override
  Future<void> saveVideoToGallery({required File file}) async =>
      throw GalException(
        type: GalExceptionType.notSupportedFormat,
        platformException: PlatformException(code: 'NOT_SUPPORTED_FORMAT'),
        stackTrace: StackTrace.empty,
      );
}

void main() {
  setUp(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDown(GetIt.I.reset);

  testWidgets('a downloaded video the gallery refuses tells the user', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: Scaffold(
          body: Builder(
            builder: (inner) {
              context = inner;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pump();
    final video = Event(
      content: {'msgtype': MessageTypes.Video, 'body': 'clip.avi'},
      type: EventTypes.Message,
      eventId: r'$video',
      senderId: '@bob:example.org',
      originServerTs: DateTime(2026, 12, 29),
      room: Room(
        id: '!r:example.org',
        client: Client('gallery-refused', database: MockDatabase()),
      ),
    );
    final gallery = _GalleryRefusingFormat();

    await tester.runAsync(() async {
      await gallery.saveSelectedEventToGallery(context, video);
      await gallery.onDownloaded(video, context);
    });
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text(L10n.of(context)!.saveFileToDownloadsError),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
