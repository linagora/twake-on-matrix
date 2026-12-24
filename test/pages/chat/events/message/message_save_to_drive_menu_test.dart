// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/images_builder/media_album_scope.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_progress.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/download_manager/download_manager.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/media_album_context_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../fake_client.dart';
import '../../../drive_save/support/drive_save_harness.dart';

const _roomId = '!room:example.org';
const _eventId = r'$attachment';
const _withDrive = DriveConfig(
  ssoUrl: 'https://sso.example.org',
  ssoClientId: 'chat',
);
const _withoutDrive = DriveConfig(ssoUrl: '', ssoClientId: '');
const _url = {'url': 'mxc://example.org/a'};
const _tooBigToPlayInTheBubble = {
  'info': {'size': 30 * 1024 * 1024},
};

class _NoSavedMessages extends Fake implements SavedMessagesRepository {
  @override
  List<SavedMessageRef> readSavedMessages() => const [];
}

class _IdleUploadManager extends Fake implements UploadManager {
  @override
  Null getUploadStateStream(String txid) => null;
}

class _IdleDownloadManager extends Fake implements DownloadManager {
  @override
  Null getDownloadStateStream(String eventId) => null;
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-save-to-drive-menu-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.org';
}

Widget _appWith(ProviderContainer container, Widget body) =>
    UncontrolledProviderScope(
      container: container,
      child: ThemeBuilder(
        builder: (context, _) => MaterialApp(
          locale: const Locale('en'),
          scrollBehavior: CustomScrollBehavior(),
          localizationsDelegates: const [
            L10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: L10n.supportedLocales,
          theme: TwakeThemes.buildTheme(context, Brightness.light),
          home: Scaffold(body: body),
        ),
      ),
    );

Future<void> _pressMore(WidgetTester tester) async {
  await tester.longPress(find.byType(MessageContentWithTimestampBuilder));
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.text('More'));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final room = Room(id: _roomId, client: _FakeClient());
  late DriveSaveHarness drive;
  late ValueNotifier<bool> chatOpen;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });
  tearDown(() => PlatformInfos.isTestingForIOS = false);

  Event eventOf(
    Map<String, Object?> content, {
    String eventId = _eventId,
    String type = EventTypes.Message,
  }) => Event(
    content: {'body': 'plan.pdf', ...content},
    type: type,
    eventId: eventId,
    senderId: '@bob:example.org',
    originServerTs: DateTime.utc(2026, 12, 17),
    status: EventStatus.synced,
    room: room,
  );

  Future<void> openMenuOf(
    WidgetTester tester,
    List<Event> events, {
    DriveConfig config = _withDrive,
    double width = 400,
  }) async {
    drive = DriveSaveHarness(
      moreOverrides: [
        driveConfigProvider.overrideWithValue(config),
        savedMessagesRepositoryProvider.overrideWithValue(_NoSavedMessages()),
      ],
    );
    getIt.registerSingleton<UploadManager>(_IdleUploadManager());
    getIt.registerSingleton<DownloadManager>(_IdleDownloadManager());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    final isHoverNotifier = ValueNotifier<String?>(null);
    addTearDown(isHoverNotifier.dispose);
    chatOpen = ValueNotifier(true);
    addTearDown(chatOpen.dispose);
    final message = Message(
      events.first,
      timeline: Timeline(
        room: room,
        chunk: TimelineChunk(events: events.reversed.toList()),
      ),
      isHoverNotifier: isHoverNotifier,
      listHorizontalActionMenu: const [],
      maxWidth: width,
      listAction: const [],
      selectMode: false,
    );
    await tester.pumpWidget(
      _appWith(
        drive.container,
        ValueListenableBuilder(
          valueListenable: chatOpen,
          builder: (_, isOpen, _) => switch ((isOpen, events.length)) {
            (false, _) => const SizedBox(),
            (true, 1) => message,
            (true, _) => MediaAlbumScope<Event>(
              members: events,
              idOf: mediaAlbumEventId,
              child: message,
            ),
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await _pressMore(tester);
  }

  Future<void> openMenu(
    WidgetTester tester,
    Map<String, Object?> content, {
    DriveConfig config = _withDrive,
  }) => openMenuOf(tester, [eventOf(content)], config: config);

  final saveToDrive = find.text('Save to Drive');
  final spinner = find.descendant(
    of: find.byType(Message),
    matching: find.byKey(DriveSaveSpinner.spinnerKey),
  );
  final message = find.byType(MessageContentWithTimestampBuilder);

  for (final msgtype in [
    MessageTypes.File,
    MessageTypes.Image,
    MessageTypes.Video,
    MessageTypes.Audio,
  ]) {
    testWidgets('$msgtype is saved to Drive from its menu, with a spinner over '
        'the attachment while it saves and nothing under the message', (
      tester,
    ) async {
      await openMenu(tester, {
        'msgtype': msgtype,
        ..._url,
        ..._tooBigToPlayInTheBubble,
      });
      final upload = Completer<DriveSaveOutcome>();
      drive.uploads.onUpload = () => upload.future;
      expect(spinner, findsNothing);
      await tester.tap(saveToDrive);
      await tester.pump(const Duration(seconds: 1));

      expect(drive.attachments.fetched, [
        const DriveAttachmentRef(roomId: _roomId, eventId: _eventId),
      ]);
      expect(spinner, findsOneWidget);
      final whileSaving = tester.getRect(message);

      upload.complete(
        const DriveSaved(DriveSavedFile(fileId: 'file-1', name: 'plan.pdf')),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(spinner, findsNothing);
      expect(tester.getRect(message), whileSaving);
      expect(find.text('Saved to Drive'), findsNothing);
    });
  }

  testWidgets('an encrypted file offers it, with the Drive logo in its own '
      'colours', (tester) async {
    await openMenu(tester, {'msgtype': MessageTypes.File, 'file': _url});

    expect(saveToDrive, findsOneWidget);
    final logo = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .singleWhere((svg) => '${svg.bytesLoader}'.contains('ic_twake_drive'));
    expect(logo.colorFilter, isNull);
  });

  testWidgets('a sticker does not offer it', (tester) async {
    await openMenuOf(tester, [eventOf(_url, type: EventTypes.Sticker)]);

    expect(saveToDrive, findsNothing);
  });

  testWidgets('an album saves every image from its menu, with a spinner over '
      'each image while it saves', (tester) async {
    final album = [
      for (final id in [r'$a', r'$b', r'$c'])
        eventOf({'msgtype': MessageTypes.Image, ..._url}, eventId: id),
    ];
    await openMenuOf(tester, album, width: 600);
    final upload = Completer<DriveSaveOutcome>();
    drive.uploads.onUpload = () => upload.future;
    await tester.tap(saveToDrive);
    await tester.pump(const Duration(seconds: 1));

    expect(drive.attachments.fetched, [
      const DriveAttachmentRef(roomId: _roomId, eventId: r'$a'),
    ]);
    expect(spinner, findsNWidgets(3));

    upload.complete(
      const DriveSaved(DriveSavedFile(fileId: 'file-1', name: 'a.png')),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(drive.attachments.fetched, [
      for (final event in album)
        DriveAttachmentRef(roomId: _roomId, eventId: event.eventId),
    ]);
    expect(spinner, findsNothing);
  });

  testWidgets('an album saves only the images that can be saved', (
    tester,
  ) async {
    final album = [
      eventOf({'msgtype': MessageTypes.Image, ..._url}, eventId: r'$a'),
      eventOf({'msgtype': MessageTypes.Image}, eventId: r'$b'),
      eventOf({'msgtype': MessageTypes.Image, ..._url}, eventId: r'$c'),
    ];
    await openMenuOf(tester, album, width: 600);
    drive.uploads.onUpload = () async =>
        const DriveSaved(DriveSavedFile(fileId: 'file-1', name: 'a.png'));
    await tester.tap(saveToDrive);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(drive.attachments.fetched, [
      const DriveAttachmentRef(roomId: _roomId, eventId: r'$a'),
      const DriveAttachmentRef(roomId: _roomId, eventId: r'$c'),
    ]);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('an album of an account without Drive does not offer it', (
    tester,
  ) async {
    await openMenuOf(
      tester,
      [
        for (final id in [r'$a', r'$b'])
          eventOf({'msgtype': MessageTypes.Image, ..._url}, eventId: id),
      ],
      config: _withoutDrive,
      width: 600,
    );
    expect(saveToDrive, findsNothing);
  });

  testWidgets('a text does not offer it', (tester) async {
    await openMenu(tester, {'msgtype': MessageTypes.Text});
    expect(saveToDrive, findsNothing);
  });

  testWidgets('an account without Drive does not offer it', (tester) async {
    await openMenu(tester, {
      'msgtype': MessageTypes.File,
      ..._url,
    }, config: _withoutDrive);
    expect(saveToDrive, findsNothing);
  });

  testWidgets('a desktop does not offer it', (tester) async {
    PlatformInfos.isTestingForIOS = false;
    await openMenu(tester, {'msgtype': MessageTypes.File, ..._url});
    expect(saveToDrive, findsNothing);
  });

  testWidgets('an upload that throws an exception is logged as an error, and '
      'takes the spinner away', (tester) async {
    await openMenu(tester, {'msgtype': MessageTypes.File, ..._url});
    Logs().outputEvents.clear();
    drive.uploads.onUpload = () async => throw const FormatException('broken');
    await tester.tap(saveToDrive);
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(drive.attachments.fetched, hasLength(1));
    expect(spinner, findsNothing);
    expect(
      Logs().outputEvents.where(
        (event) =>
            event.title == 'MessageContentWithTimestampBuilder::_saveToDrive',
      ),
      [
        isA<LogEvent>()
            .having((event) => event.level, 'level', Level.error)
            .having((event) => event.exception, 'exception', isFormatException),
      ],
    );
  });

  testWidgets('a second Save to Drive of a file that is saving uploads it '
      'once', (tester) async {
    await openMenu(tester, {'msgtype': MessageTypes.File, ..._url});
    final upload = Completer<DriveSaveOutcome>();
    drive.uploads.onUpload = () => upload.future;
    await tester.tap(saveToDrive);
    await tester.pump(const Duration(seconds: 1));

    await _pressMore(tester);
    await tester.tap(saveToDrive);
    await tester.pump(const Duration(seconds: 1));

    expect(drive.attachments.fetched, hasLength(1));
    expect(drive.uploads.uploads, hasLength(1));
    upload.complete(
      const DriveSaved(DriveSavedFile(fileId: 'file-1', name: 'plan.pdf')),
    );
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a chat closed while its menu is open, as by an account '
      'switch, saves nothing', (tester) async {
    await openMenu(tester, {'msgtype': MessageTypes.File, ..._url});
    chatOpen.value = false;
    await tester.pump();

    await tester.tap(saveToDrive);
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(drive.attachments.fetched, isEmpty);
  });
}
