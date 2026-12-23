import 'package:dartz/dartz.dart' show Either, Right;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_localized_locales/flutter_localized_locales.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/room/delete_event_state.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/mixins/delete_event_mixin.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../lenient_database.dart';
import 'delete_dialog_expectations.dart';

class _FakeDeleteEventInteractor extends DeleteEventInteractor {
  final deletedIds = <String>[];

  @override
  Stream<Either<Failure, Success>> execute(Event event) async* {
    deletedIds.add(event.eventId);
    yield Right(DeleteEventSuccess());
  }
}

class _DeleteMessageHost extends StatefulWidget {
  const _DeleteMessageHost({required this.event});

  final Event event;

  @override
  State<_DeleteMessageHost> createState() => _DeleteMessageHostState();
}

class _DeleteMessageHostState extends State<_DeleteMessageHost>
    with DeleteEventMixin {
  @override
  void dispose() {
    disposeDeleteEventMixin();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => deleteEventAction(context, widget.event),
    child: const Text('open-delete-message'),
  );
}

late Room _room;

Event _message(EventStatus status) => Event(
  status: status,
  senderId: '@bob:example.com',
  type: 'm.room.message',
  room: _room,
  eventId: 'message-1',
  content: {'msgtype': 'm.text', 'body': 'hello'},
  originServerTs: DateTime.utc(2026, 11, 29),
);

late _FakeDeleteEventInteractor _interactor;

Future<void> _openDialog(
  WidgetTester tester, {
  EventStatus status = EventStatus.synced,
}) async {
  _interactor = _FakeDeleteEventInteractor();
  if (getIt.isRegistered<DeleteEventInteractor>()) {
    getIt.unregister<DeleteEventInteractor>();
  }
  getIt.registerSingleton<DeleteEventInteractor>(_interactor);
  await tester.pumpWidget(
    ThemeBuilder(
      builder: (context, themeMode, primaryColor) => MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          LocaleNamesLocalizationsDelegate(),
          L10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: LocalizationService.supportedLocales,
        theme: TwakeThemes.buildTheme(context, Brightness.light, primaryColor),
        home: Scaffold(body: _DeleteMessageHost(event: _message(status))),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open-delete-message'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    _room = await getLenientRoom('!delete-message:example.com');
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('the dialog asks "Delete this message?"', (tester) async {
    await _openDialog(tester);

    expect(find.text('Delete this message?'), findsOneWidget);
  });

  testWidgets('the dialog says the message goes for everyone, for good', (
    tester,
  ) async {
    await _openDialog(tester);

    expect(find.text(sentMessageDeleteNoticeEn), findsOneWidget);
  });

  testLocalOnlyDeleteConfirmation(
    DeleteConfirmation(
      name: 'message',
      title: 'Delete this message?',
      open: (tester) => _openDialog(tester, status: EventStatus.error),
    ),
  );

  testWidgets('the Delete button is red with white text', (tester) async {
    await _openDialog(tester);

    expectDeleteButtonIsRedWithWhiteText(tester);
  });

  testDeleteConfirmation(
    const DeleteConfirmation(
      name: 'message',
      title: 'Delete this message?',
      open: _openDialog,
    ),
    deletedIdsSinceOpening: () => _interactor.deletedIds,
  );

  testWidgets('tapping Delete deletes the message', (tester) async {
    await _openDialog(tester);
    expect(_interactor.deletedIds, isEmpty);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(_interactor.deletedIds, ['message-1']);
    expect(find.text('Delete this message?'), findsNothing);
  });

  testWidgets('tapping Cancel keeps the message', (tester) async {
    await _openDialog(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(_interactor.deletedIds, isEmpty);
    expect(find.text('Delete this message?'), findsNothing);
  });
}
