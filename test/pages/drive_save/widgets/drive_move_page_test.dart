import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_folder_picker_failed.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/drive_save/drive_organize_controller.dart';
import 'package:twake_chat/pages/drive_save/states/drive_organize_state.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_move_page.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_notices.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';
import 'package:twake_drive_picker/ui.dart'
    show DriveMoveUnknown, DriveMoveView;

import '../../../domain/drive/support/fake_drive_save.dart';
import '../support/drive_save_harness.dart';
import '../support/fake_drive_page.dart';

const _failed = "Couldn't organize the file in Twake Drive";
const _opening = 'Opening Twake Drive…';
const _savedReport = DriveSavedFile(fileId: 'file-2', name: 'report.pdf');
const _popupLimit = Duration(seconds: 10);
const _busyLimit = Duration(seconds: 30);

Map<String, Object> _movedAnswer(
  String path, {
  int files = 1,
  String name = 'photo (2).png',
}) => {
  'document': [
    for (var i = 0; i < files; i++)
      {'_id': 'file-$i', 'name': name, 'path': path},
  ],
};

final _organizeEnds =
    <
      ({
        String name,
        Future<void> Function(WidgetTester, FakeDrivePage) run,
        bool toldAfterResult,
      })
    >[
      (
        name: 'is cancelled',
        run: (_, page) async => page.say('cancel'),
        toldAfterResult: false,
      ),
      (
        name: 'fails',
        run: (_, page) async => page.say('error'),
        toldAfterResult: true,
      ),
      (
        name: 'moves the file',
        run: (tester, page) async {
          page.say('ready');
          await tester.pump();
          page.say('done', _movedAnswer('/Work/photo.png'));
        },
        toldAfterResult: true,
      ),
      (
        name: 'is unconfirmed',
        run: (tester, _) async => tester
            .widget<DriveMoveView>(find.byType(DriveMoveView))
            .onOutcome(const DriveMoveUnknown()),
        toldAfterResult: true,
      ),
    ];

void main() {
  late DriveSaveHarness drive;
  late FakeDrivePages pages;

  final picker = find.byType(DriveMovePage, skipOffstage: false);
  final toast = find.byType(TwakeToast);
  final closeButton = find.ancestor(
    of: find.byType(CloseButtonIcon),
    matching: find.byType(IconButton),
  );

  DriveIntent moveIntent(int number) => driveIntent(
    'move-$number',
  ).copyWith(client: 'https://alice.twake.example');

  setUp(() {
    InAppWebViewPlatform.instance = pages = FakeDrivePages();
    drive = DriveSaveHarness();
    drive.intents.onCreate = () async =>
        moveIntent(drive.intents.actions.length);
  });

  final chat = find.text('chat');

  DriveOrganizeState organizeState() =>
      drive.container.read(driveOrganizeControllerProvider);

  Future<void> save(WidgetTester tester) async {
    await drive.pump(tester, const Text('chat'));
    await drive.controller.save(photo);
    await tester.pumpAndSettle();
  }

  Future<void> saveBoth(WidgetTester tester) async {
    drive.uploads.onUpload = () async {
      drive.uploads.onUpload = () async => const DriveSaved(_savedReport);
      return const DriveSaved(savedPhoto);
    };
    await drive.pump(tester, const Text('chat'));
    await Future.wait([photo, report].map(drive.controller.save));
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<FakeDrivePage> openPicker(
    WidgetTester tester, {
    Future<void> Function(WidgetTester tester)? saving,
  }) async {
    await (saving ?? save)(tester);
    await tester.tap(find.text('Organize'));
    await settle(tester);
    expect(picker, findsOneWidget);
    return pages.opened.single;
  }

  Future<Completer<DriveIntent>> organizeWhilePreparing(
    WidgetTester tester,
  ) async {
    await save(tester);
    final intent = Completer<DriveIntent>();
    drive.intents.onCreate = () => intent.future;
    await tester.tap(find.text('Organize'));
    await settle(tester);
    expect(find.text(_opening), findsOneWidget);
    return intent;
  }

  void expectFailedWithRetry() {
    expect(find.text(_failed), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  }

  Future<void> openNextScreen(WidgetTester tester) async {
    unawaited(
      drive.navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('next screen')),
      ),
    );
    await settle(tester);
  }

  Future<void> expectSilentlyClosed(WidgetTester tester) async {
    await settle(tester);
    expect(picker, findsNothing);
    expect(toast, findsNothing);
    expect(organizeState(), const DriveOrganizeState.idle());
    expect(pages.opened.every((page) => page.closed), isTrue);
    await tester.pump(_popupLimit);
  }

  Future<void> sayDone(
    WidgetTester tester,
    FakeDrivePage page,
    Map<String, Object> answer,
  ) async {
    page.say('ready');
    await tester.pump();
    page.say('done', answer);
  }

  Future<void> sayMoved(
    WidgetTester tester,
    FakeDrivePage page,
    String path, {
    int files = 1,
  }) => sayDone(tester, page, _movedAnswer(path, files: files));

  Future<void> expectMoved(
    WidgetTester tester,
    FakeDrivePage page,
    (String path, String message) move, {
    int files = 1,
  }) async {
    await sayMoved(tester, page, move.$1, files: files);
    await settle(tester);

    expect(picker, findsNothing);
    expect(find.descendant(of: toast, matching: find.text(move.$2)), findsOne);
    await tester.pump(_popupLimit);
  }

  testWidgets('Organize opens the folder picker for the saved file', (
    tester,
  ) async {
    final page = await openPicker(tester);
    page.say('ready');
    await tester.pump();

    expect(
      page.scripts.single,
      contains('{"fileIds":["file-1"],"confirmLabel":"Save to"}'),
    );
    expect(
      tester.widget(find.byType(DriveMoveView)).key,
      const ValueKey('move-2'),
    );
    expect(
      (drive.intents.actions.last, drive.uploads.uploads.length),
      (DriveFileIntentAction.move, 1),
    );
    await tester.pump(_popupLimit);
  });

  for (final (path, message) in [
    ('/Work/Photos/photo (2).png', 'photo (2).png moved to Photos'),
    ('/photo (2).png', 'photo (2).png moved to Twake Drive'),
    ('', 'File moved in Twake Drive'),
  ]) {
    testWidgets('a move to "$path" closes the picker and names the folder', (
      tester,
    ) async {
      final page = await openPicker(tester);
      await expectMoved(tester, page, (path, message));
      expect(page.closed, isTrue);
    });
  }

  testWidgets('the picker cannot be closed while Drive is busy', (
    tester,
  ) async {
    final page = await openPicker(tester);
    page
      ..say('ready')
      ..say('hideCross');
    await settle(tester);

    await tester.tap(closeButton);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(picker, findsOneWidget);
    expect(page.closed, isFalse);

    page.say('showCross');
    await settle(tester);
    await tester.tap(closeButton);
    await expectSilentlyClosed(tester);
  });

  testWidgets('the close button is greyed out in the app theme while Drive is '
      'busy', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        home: Builder(
          builder: (context) => Theme(
            data: TwakeThemes.buildTheme(context, Brightness.light),
            child: DriveMovePage(
              onDisposed: (_) {},
              request: DriveMoveRequest(
                intent: moveIntent(1),
                fileIds: const ['file-1'],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    Color? iconColor() =>
        IconTheme.of(tester.element(find.byType(CloseButtonIcon))).color;
    final enabled = iconColor();
    final page = pages.opened.single;

    page.say('ready');
    await tester.pump();
    page.say('hideCross');
    await settle(tester);
    expect(iconColor()!.a, closeTo(0.38, 0.01));

    page.say('showCross');
    await settle(tester);
    expect(iconColor(), enabled);
    expect(enabled!.a, greaterThan(0.6));
  });

  testWidgets('the back gesture closes the picker once Drive is not busy any '
      'more', (tester) async {
    final page = await openPicker(tester);
    page
      ..say('ready')
      ..say('hideCross')
      ..say('showCross');
    await settle(tester);

    await tester.binding.handlePopRoute();
    await expectSilentlyClosed(tester);
  });

  for (final (name, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('the close button', (tester) => tester.tap(closeButton)),
    ('the back gesture', (tester) async => tester.binding.handlePopRoute()),
  ]) {
    testWidgets('$name leaves a picker that is busy for too long, and the move '
        'is told as unconfirmed', (tester) async {
      final page = await openPicker(tester);
      page
        ..say('ready')
        ..say('hideCross');
      await tester.pump();
      await tester.pump(_busyLimit - const Duration(seconds: 1));
      await leave(tester);
      await settle(tester);
      expect(picker, findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await leave(tester);
      await settle(tester);
      expect(picker, findsNothing);
      expect(organizeState(), const DriveOrganizeState.unconfirmed(count: 1));
      expect(toast, findsOneWidget);
      await tester.pump(_popupLimit);
    });
  }

  testWidgets('a picker that was busy for too long closes as a cancel once '
      'Drive is done', (tester) async {
    final page = await openPicker(tester);
    page
      ..say('ready')
      ..say('hideCross');
    await tester.pump();
    await tester.pump(_busyLimit);
    page.say('showCross');
    await settle(tester);

    await tester.tap(closeButton);
    await expectSilentlyClosed(tester);
  });

  testWidgets('a picker that was busy for a moment closes as a cancel however '
      'long the user stays', (tester) async {
    final page = await openPicker(tester);
    page
      ..say('ready')
      ..say('hideCross')
      ..say('showCross');
    await tester.pump();
    await tester.pump(_busyLimit);

    await tester.tap(closeButton);
    await expectSilentlyClosed(tester);
  });

  testWidgets('an account switch closes a picker that is busy', (tester) async {
    final page = await openPicker(tester);
    page
      ..say('ready')
      ..say('hideCross');
    await tester.pump();

    drive.switchAccount();
    await expectSilentlyClosed(tester);
    await tester.pump(_busyLimit);
  });

  testWidgets('a move that ends while Drive is busy still closes the picker', (
    tester,
  ) async {
    final page = await openPicker(tester);
    page
      ..say('ready')
      ..say('hideCross');
    await tester.pump();
    await expectMoved(tester, page, (
      '/Work/Photos/photo (2).png',
      'photo (2).png moved to Photos',
    ));
  });

  testWidgets('a long file name is shortened so the folder stays readable', (
    tester,
  ) async {
    final page = await openPicker(tester);
    await sayDone(
      tester,
      page,
      _movedAnswer(
        '/Work/Photos/x.jpg',
        name: 'image_picker_7A9B2C1D-4E5F-6789-ABCD-0123456789EF.jpg',
      ),
    );
    await settle(tester);

    expect(
      find.text('image_picker…56789EF.jpg moved to Photos'),
      findsOneWidget,
    );
    await tester.pump(_popupLimit);
  });

  for (final (path, message) in [
    ('/Work/Photos/photo (2).png', '2 files moved to Photos'),
    ('/photo (2).png', '2 files moved to Twake Drive'),
    ('', '2 files moved in Twake Drive'),
  ]) {
    testWidgets('a move of several files to "$path" counts them', (
      tester,
    ) async {
      final page = await openPicker(tester, saving: saveBoth);
      page.say('ready');
      await tester.pump();
      expect(page.scripts.single, contains('"fileIds":["file-1","file-2"]'));

      await expectMoved(tester, page, (path, message), files: 2);
    });
  }

  for (final (path, message) in [
    (
      '/Work/Photos/photo (2).png',
      '1 of 2 files are in Photos. '
          'Files with the same name were replaced.',
    ),
    (
      '',
      '1 of 2 files are in the folder. '
          'Files with the same name were replaced.',
    ),
    (
      '/photo (2).png',
      '1 of 2 files are in Twake Drive. '
          'Files with the same name were replaced.',
    ),
  ]) {
    testWidgets('Drive naming fewer files than sent to "$path" tells how many '
        'are there and that the others were replaced, not as a failure', (
      tester,
    ) async {
      final page = await openPicker(tester, saving: saveBoth);
      await sayMoved(tester, page, path);
      await settle(tester);

      expect(find.text(message), findsOneWidget);
      expect(tester.widget<TwakeToast>(toast).kind, TwakeToastKind.info);
      expect(
        organizeState(),
        DriveOrganizeState.organizedWithReplacement(
          DriveOrganizedFile(name: 'photo (2).png', path: path),
          count: 1,
          total: 2,
        ),
      );
      await tester.pump(_popupLimit);
      await settle(tester);
      expect(find.text(message), findsNothing);
    });
  }

  testWidgets('a move that replaced files offers no Retry, so the moved files '
      'are not sent again', (tester) async {
    final first = await openPicker(tester, saving: saveBoth);
    await sayMoved(tester, first, '/Work/Photos/photo (2).png');
    await settle(tester);

    expect(tester.widget<TwakeToast>(toast).action, isNull);
    expect(find.text('Retry'), findsNothing);
    expect(pages.opened, [same(first)]);
    await tester.pump(_popupLimit);
    await settle(tester);
    expect(toast, findsNothing);
    expect(pages.opened, [same(first)]);
  });

  testWidgets('a cancel in Drive closes the picker without a message', (
    tester,
  ) async {
    final page = await openPicker(tester);
    page.say('cancel');
    await expectSilentlyClosed(tester);
  });

  testWidgets('the picker has the header of every page, with a close '
      'button', (tester) async {
    await openPicker(tester);

    final header = find.byType(TwakeAppBar);
    expect(tester.widget<TwakeAppBar>(header).title, 'Organize');
    expect(find.descendant(of: header, matching: closeButton), findsOneWidget);
  });

  testWidgets('the close button closes the picker without a message', (
    tester,
  ) async {
    await openPicker(tester);
    await tester.tap(closeButton);
    await expectSilentlyClosed(tester);
  });

  testWidgets('the system back closes the picker without a message', (
    tester,
  ) async {
    await openPicker(tester);
    await tester.binding.handlePopRoute();
    await expectSilentlyClosed(tester);
  });

  testWidgets('a result after the picker has gone changes nothing', (
    tester,
  ) async {
    await openPicker(tester);
    final lateOutcome = tester
        .widget<DriveMoveView>(find.byType(DriveMoveView))
        .onOutcome;
    await tester.tap(closeButton);
    await expectSilentlyClosed(tester);

    lateOutcome(const DriveMoveUnknown());
    await settle(tester);

    expect(toast, findsNothing);
    expect(organizeState(), const DriveOrganizeState.idle());
  });

  testWidgets('a result while the picker is closing keeps the screen below', (
    tester,
  ) async {
    final page = await openPicker(tester);
    await tester.tap(closeButton);
    await tester.pump(const Duration(milliseconds: 50));
    page.say('cancel');
    await expectSilentlyClosed(tester);
    expect(chat, findsOneWidget);
  });

  for (final (name, closeUnder) in <(String, void Function(FakeDrivePage))>[
    (
      'a result under another screen leaves that screen open',
      (page) => page.say('cancel'),
    ),
    (
      'an account switch leaves a screen above the picker',
      (_) => drive.switchAccount(),
    ),
  ]) {
    testWidgets(name, (tester) async {
      final page = await openPicker(tester);
      await openNextScreen(tester);

      closeUnder(page);
      await expectSilentlyClosed(tester);
      expect(find.text('next screen'), findsOneWidget);
    });
  }

  testWidgets('an error of Drive closes the picker and is told', (
    tester,
  ) async {
    final page = await openPicker(tester);
    page.say('error');
    await settle(tester);

    expect(picker, findsNothing);
    expect(
      organizeState(),
      const DriveOrganizeState.notOrganized([savedPhoto]),
    );
    expectFailedWithRetry();
    await tester.pump(_popupLimit);
    expect(find.text(_failed), findsOneWidget);
    await tester.tap(find.byKey(TwakeToast.closeKey));
    await settle(tester);
    expect(toast, findsNothing);
  });

  testWidgets('a page lost after the send is told as unconfirmed, without '
      'Retry', (tester) async {
    await openPicker(tester, saving: saveBoth);
    tester
        .widget<DriveMoveView>(find.byType(DriveMoveView))
        .onOutcome(const DriveMoveUnknown());
    await settle(tester);

    expect(picker, findsNothing);
    expect(
      find.text("Couldn't confirm the move of 2 files. Check Twake Drive."),
      findsOneWidget,
    );
    final shown = tester.widget<TwakeToast>(toast);
    expect((shown.kind, shown.action), (TwakeToastKind.info, null));
    expect(organizeState(), const DriveOrganizeState.unconfirmed(count: 2));
    await tester.pump(_popupLimit);
  });

  testWidgets('Retry opens the picker again for the same files', (
    tester,
  ) async {
    final first = await openPicker(tester, saving: saveBoth);
    first.say('error');
    await settle(tester);
    expect(
      find.text("Couldn't organize the files in Twake Drive"),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await settle(tester);

    expect(picker, findsOneWidget);
    expect(toast, findsNothing);
    final again = pages.opened.last;
    again.say('ready');
    await tester.pump();
    expect(again, isNot(same(first)));
    expect(again.scripts.single, contains('"fileIds":["file-1","file-2"]'));
    await tester.tap(closeButton);
    await expectSilentlyClosed(tester);
  });

  void reportSaves() =>
      drive.uploads.onUpload = () async => const DriveSaved(_savedReport);

  Future<void> saveReportWhileOrganizing(WidgetTester tester) async {
    reportSaves();
    await drive.controller.save(report);
    await settle(tester);
  }

  group('a save that ends during Organize', () {
    Future<void> expectHeldReportShown(WidgetTester tester) async {
      expect(find.text('Saved to Drive'), findsOneWidget);
      await tester.tap(find.text('Organize'));
      await settle(tester);
      final next = pages.opened.last;
      next.say('ready');
      await tester.pump();
      expect(next.scripts.single, contains('"fileIds":["file-2"]'));
      await tester.tap(closeButton);
      await expectSilentlyClosed(tester);
    }

    testWidgets('leaves the picker alone and is told when the moved toast '
        'closes, with its own Organize', (tester) async {
      final page = await openPicker(tester);
      await saveReportWhileOrganizing(tester);

      expect(picker, findsOneWidget);
      expect(toast, findsNothing);

      await sayMoved(tester, page, '/Work/Photos/photo (2).png');
      await settle(tester);
      expect(find.text('photo (2).png moved to Photos'), findsOneWidget);
      expect(find.text('Saved to Drive'), findsNothing);

      await tester.tap(find.byKey(TwakeToast.closeKey));
      await settle(tester);
      await expectHeldReportShown(tester);
    });

    testWidgets('is told at once when the picker is cancelled', (tester) async {
      final page = await openPicker(tester);
      await saveReportWhileOrganizing(tester);

      page.say('cancel');
      await settle(tester);

      expect(picker, findsNothing);
      await expectHeldReportShown(tester);
    });

    testWidgets('does not replace "Opening Twake Drive…" and is told after '
        'the failure toast closes', (tester) async {
      final intent = await organizeWhilePreparing(tester);

      drive.intents.onCreate = () async =>
          moveIntent(drive.intents.actions.length);
      await saveReportWhileOrganizing(tester);
      expect(find.text(_opening), findsOneWidget);
      expect(find.text('Saved to Drive'), findsNothing);

      intent.completeError(const DriveIntentFailed());
      await settle(tester);
      expect(find.text(_failed), findsOneWidget);
      await tester.pump(_popupLimit);
      expect(find.text('Saved to Drive'), findsNothing);

      await tester.tap(find.byKey(TwakeToast.closeKey));
      await settle(tester);
      await expectHeldReportShown(tester);
    });

    testWidgets('is told after another toast that took the place of the '
        'failure toast before it was seen', (tester) async {
      final intent = await organizeWhilePreparing(tester);
      drive.intents.onCreate = () async =>
          moveIntent(drive.intents.actions.length);
      await saveReportWhileOrganizing(tester);

      intent.completeError(const DriveIntentFailed());
      await tester.pump();
      expect(find.text(_opening), findsOneWidget);
      TwakeSnackBar.show(tester.element(chat), 'Link copied');
      await settle(tester);
      expect(find.text('Link copied'), findsOneWidget);
      expect(find.text('Saved to Drive'), findsNothing);

      await tester.pump(_popupLimit);
      await settle(tester);
      expect(find.text('Saved to Drive'), findsOneWidget);
    });

    testWidgets('stays held through a Retry until that Organize ends', (
      tester,
    ) async {
      final first = await openPicker(tester);
      await saveReportWhileOrganizing(tester);
      first.say('error');
      await settle(tester);

      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(picker, findsOneWidget);
      expect(toast, findsNothing);

      pages.opened.last.say('cancel');
      await settle(tester);
      await expectHeldReportShown(tester);
    });

    testWidgets('several are told as one toast', (tester) async {
      const album = DriveAttachmentRef(
        roomId: '!room:example.org',
        eventId: r'$3',
      );
      final page = await openPicker(tester);
      await saveReportWhileOrganizing(tester);
      drive.uploads.onUpload = () async =>
          const DriveNotSaved(DriveSaveFailure.rejected);
      await drive.controller.save(album);
      await settle(tester);
      expect(toast, findsNothing);

      page.say('cancel');
      await settle(tester);

      expect(
        find.text("Saved to Drive\nCouldn't save to Twake Drive"),
        findsOneWidget,
      );
      expect(toast, findsOneWidget);
      expect(find.text('Organize'), findsOneWidget);
      await tester.pump(_popupLimit);
    });

    testWidgets('is dropped by an account switch', (tester) async {
      await openPicker(tester);
      await saveReportWhileOrganizing(tester);

      drive.switchAccount();
      await expectSilentlyClosed(tester);
      expect(find.text('Saved to Drive'), findsNothing);
    });
  });

  group('a save held by Organize', () {
    Future<void> expectToldOnce(WidgetTester tester) async {
      expect(find.text('Saved to Drive'), findsOneWidget);
      await tester.tap(find.byKey(TwakeToast.closeKey));
      await settle(tester);
      await tester.pump(_popupLimit);
      expect(toast, findsNothing);
    }

    Future<void> nothingAfterTheEnd(WidgetTester tester) async {}

    final phases =
        <
          ({
            String name,
            Future<FakeDrivePage> Function(WidgetTester) open,
            Future<void> Function(WidgetTester) afterEnd,
          })
        >[
          (
            name: 'while Drive opens',
            open: (tester) async {
              final intent = await organizeWhilePreparing(tester);
              drive.intents.onCreate = () async =>
                  moveIntent(drive.intents.actions.length);
              await saveReportWhileOrganizing(tester);
              intent.complete(moveIntent(2));
              await settle(tester);
              return pages.opened.single;
            },
            afterEnd: nothingAfterTheEnd,
          ),
          (
            name: 'while the picker is open',
            open: (tester) async {
              final page = await openPicker(tester);
              await saveReportWhileOrganizing(tester);
              return page;
            },
            afterEnd: nothingAfterTheEnd,
          ),
          (
            name: 'after the picker closed',
            open: openPicker,
            afterEnd: saveReportWhileOrganizing,
          ),
        ];

    for (final phase in phases) {
      for (final end in _organizeEnds) {
        testWidgets('${phase.name}, when Organize ${end.name}, is told once', (
          tester,
        ) async {
          final page = await phase.open(tester);
          await end.run(tester, page);
          await settle(tester);
          await phase.afterEnd(tester);

          if (end.toldAfterResult) {
            expect(find.text('Saved to Drive'), findsNothing);
            await tester.tap(find.byKey(TwakeToast.closeKey));
            await settle(tester);
          }
          await expectToldOnce(tester);
        });
      }
    }
  });

  testWidgets('Organize tells that Drive is opening until the picker opens', (
    tester,
  ) async {
    final intent = await organizeWhilePreparing(tester);
    expect(picker, findsNothing);

    intent.complete(moveIntent(2));
    await settle(tester);

    expect(picker, findsOneWidget);
    expect(find.text(_opening), findsNothing);
    await tester.pump(DriveSaveNotices.openingToastLimit);
  });

  testWidgets('a picker that cannot be prepared is told and not opened', (
    tester,
  ) async {
    final intent = await organizeWhilePreparing(tester);

    intent.completeError(const DriveIntentFailed());
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(pages.opened, isEmpty);
    expect(find.text(_opening), findsNothing);
    expectFailedWithRetry();
    await tester.pump(_popupLimit);
  });

  testWidgets('a picker without a screen to open on is told', (tester) async {
    await getIt.reset();
    Logs().outputEvents.clear();
    drive = DriveSaveHarness(hasNavigator: false);
    await save(tester);
    await tester.tap(find.text('Organize'));
    await settle(tester);

    expect(pages.opened, isEmpty);
    expect(find.text(_failed), findsOneWidget);
    expect(
      Logs().outputEvents.where(
        (event) =>
            event.title == 'DriveOrganizeController::organize' &&
            event.exception is DriveFolderPickerFailed,
      ),
      hasLength(1),
    );
    await tester.pump(_popupLimit);
  });

  for (final elapsed in [Duration.zero, const Duration(milliseconds: 50)]) {
    testWidgets(
      'an account switch ${elapsed.inMilliseconds} ms into the close is safe',
      (tester) async {
        await openPicker(tester);
        tester.widget<IconButton>(closeButton).onPressed!();
        if (elapsed > Duration.zero) await tester.pump(elapsed);
        drive.switchAccount();
        await expectSilentlyClosed(tester);
        expect(chat, findsOneWidget);
      },
    );
  }

  testWidgets('a busy picker the app takes off the screen is told as '
      'unconfirmed', (tester) async {
    final page = await openPicker(tester);
    page
      ..say('ready')
      ..say('hideCross');
    await settle(tester);

    drive.navigatorKey.currentState!.pop();
    await settle(tester);

    expect(picker, findsNothing);
    expect(organizeState(), const DriveOrganizeState.unconfirmed(count: 1));
    await tester.pump(_popupLimit);
  });

  testWidgets('a picker whose app is replaced before it is seen ends the '
      'Organize', (tester) async {
    final intent = await organizeWhilePreparing(tester);
    intent.complete(moveIntent(2));
    await tester.idle();
    expect(organizeState(), isA<DriveOrganizeChoosingFolder>());

    drive.isAppReplaced.value = true;
    await settle(tester);

    expect(pages.opened, isEmpty);
    expect(organizeState(), const DriveOrganizeState.idle());
    await tester.pump(_popupLimit);
  });

  for (final (phase, events, busyFor, message) in [
    ('while it waits for a folder', ['ready'], Duration.zero, null),
    (
      'while Drive is busy',
      ['ready', 'hideCross'],
      Duration.zero,
      "Couldn't confirm the move. Check Twake Drive.",
    ),
    (
      'after Drive was busy for too long',
      ['ready', 'hideCross'],
      _busyLimit,
      "Couldn't confirm the move. Check Twake Drive.",
    ),
  ]) {
    testWidgets('a picker whose app is replaced $phase ends the Organize, and '
        'the next one opens', (tester) async {
      final page = await openPicker(tester);
      events.forEach(page.say);
      await settle(tester);
      await tester.pump(busyFor);

      drive.isAppReplaced.value = true;
      await settle(tester);
      expect(picker, findsNothing);
      expect(toast, message == null ? findsNothing : findsOneWidget);
      if (message != null) expect(find.text(message), findsOneWidget);

      drive.isAppReplaced.value = false;
      await tester.pump(_popupLimit);
      await settle(tester);
      await drive.controller.save(report);
      await settle(tester);
      expect(find.text('Saved to Drive'), findsOneWidget);
      await tester.tap(find.text('Organize'));
      await settle(tester);
      expect(picker, findsOneWidget);
      await tester.pump(_popupLimit);
    });
  }

  testWidgets('an account switch closes the picker and drops the result', (
    tester,
  ) async {
    final page = await openPicker(tester);
    drive.switchAccount();
    await sayMoved(tester, page, '/Work/photo.png');
    await expectSilentlyClosed(tester);
  });

  testWidgets('an account switch while the picker is prepared opens none', (
    tester,
  ) async {
    final intent = await organizeWhilePreparing(tester);

    drive.switchAccount();
    await tester.pump();
    intent.complete(moveIntent(2));
    await expectSilentlyClosed(tester);
    expect(pages.opened, isEmpty);
  });

  testWidgets('a second Organize opens one picker', (tester) async {
    await save(tester);
    final organize = tester
        .widget<TwakeToast>(find.byType(TwakeToast))
        .action!
        .onPressed;
    organize();
    organize();
    await settle(tester);
    organize();
    await settle(tester);

    expect(picker, findsOneWidget);
    expect(pages.opened, hasLength(1));
    expect(drive.intents.actions, [
      DriveFileIntentAction.upload,
      DriveFileIntentAction.move,
    ]);
    await tester.pump(_popupLimit);
  });
}
