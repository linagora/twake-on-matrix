import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/my_status/my_status_page.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_controller.dart';
import 'package:twake_chat/pages/my_status/widgets/own_status_entry.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_item_builder.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

import '../../domain/presence/fake_own_status_repository.dart';

typedef EditorAction = Future<void> Function(StatusEditor editor);

typedef RepositorySetup = void Function(FakeOwnStatusRepository repository);

typedef PublishCase = ({
  String name,
  EditorAction act,
  String published,
  String summary,
});

typedef OpenFailureCase = ({
  String name,
  RepositorySetup fail,
  String pick,
  String shown,
  StatusPreset picked,
});

typedef LeaveCase = ({
  String name,
  Completer<void> Function(FakeOwnStatusRepository repository) holdSave,
  String? pick,
  EditorAction leave,
  Matcher entry,
  int published,
  String? shown,
});

typedef ReopenCase = ({
  String name,
  RepositorySetup before,
  RepositorySetup between,
  String shown,
});

typedef OutsideChangeCase = ({String name, String? typed, String shown});

typedef NamedSetup = ({String name, RepositorySetup setup});

typedef NamedAction = ({String name, EditorAction act});

class StatusEditor {
  StatusEditor(this.tester);

  final WidgetTester tester;
  final repository = FakeOwnStatusRepository(
    message: 'Lunch',
    preset: StatusPreset.away,
  );
  late final ProviderContainer container;

  Future<void> showEntry({
    String? userId = '@alice:s',
    double width = 400,
    TextScaler? textScaler,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeUserIdProvider.overrideWith((ref) => userId),
        ownStatusRepositoryProvider('@alice:s').overrideWithValue(repository),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
          home: const Scaffold(body: OwnStatusEntry()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open() async {
    await showEntry();
    await tapAndSettle('Set my status');
  }

  Future<void> close() async {
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> type(String text) =>
      tester.enterText(find.byType(TextField), text);

  Future<void> pressDone() async {
    await tester.showKeyboard(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
  }

  Future<void> changeOnServer(String message) async {
    repository.message = message;
    repository.changes.add(null);
    await tester.pumpAndSettle();
  }

  bool isEnabled(String label) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;

  StatusPreset? get pickedPreset => tester
      .widget<RadioGroup<StatusPreset>>(find.byType(RadioGroup<StatusPreset>))
      .groupValue;

  int get publishCount =>
      repository.calls.where((call) => call.startsWith('publish')).length;

  bool get isOpen => find.byType(MyStatusPage).evaluate().isNotEmpty;
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(() => GetIt.instance.reset());

  group('entry and editor', _entryTests);
  group('saving', _savingTests);
  group('failures', _failureTests);
  group('fresh status', _freshStatusTests);
}

void _entryTests() {
  testWidgets('opens with the saved text, preset and the five choices', _opens);
  testWidgets('shows a spinner until the status is read', _showsSpinner);
  testWidgets('shows no entry without an active account', _hidesEntry);
  testWidgets('the header is the one of every page', _sharesHeader);
  testWidgets('the entry is a settings row', _isSettingsRow);
  testWidgets('Do not disturb has the moon of the badge', _showsBadgeMoon);
  for (final scale in [1.3, 2.0]) {
    testWidgets(
      'the entry grows with a non-linear text scale of $scale',
      (t) => _growsWithText(t, scale),
    );
  }
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'every action works at 360 px and text scale $scale',
      (t) => _worksOnNarrowPhone(t, scale),
    );
  }
  testWidgets('shows no summary when available without a text', _noSummary);
  testWidgets('typing and pasting stop at 60 with a counter', _limitsText);
  testWidgets('closing without saving changes nothing', _closesUnchanged);
  testWidgets('Clear is disabled without a saved text', _clearDisabled);
  for (final unread in _unreadStatuses()) {
    testWidgets(
      'the entry shows no status ${unread.name}',
      (t) => _entryWithoutStatus(t, unread.setup),
    );
  }
}

List<NamedSetup> _unreadStatuses() => [
  (
    name: 'while it is read',
    setup: (repository) => repository.readGate = Completer<void>(),
  ),
  (name: 'when it cannot be read', setup: (r) => r.isReadFailing = true),
];

List<NamedAction> _savingTwice() => [
  (
    name: 'two taps in one frame',
    act: (editor) async {
      await editor.tester.tap(find.text('Save'));
      await editor.tester.tap(find.text('Save'));
    },
  ),
  (
    name: 'Done then Save and Done while one runs',
    act: (editor) async {
      await editor.pressDone();
      await editor.tester.pump();
      expect(editor.isEnabled('Save'), isFalse);
      await editor.tester.tap(find.text('Save'), warnIfMissed: false);
      await editor.pressDone();
    },
  ),
];

void _savingTests() {
  final cases = <PublishCase>[
    (
      name: 'Save applies the picked preset',
      act: (editor) async {
        await editor.tester.tap(find.text('On holiday'));
        await editor.tapAndSettle('Save');
      },
      published: 'publish onHoliday Lunch',
      summary: 'On holiday · Lunch',
    ),
    (
      name: 'Clear removes the text and keeps the preset',
      act: (editor) => editor.tapAndSettle('Clear'),
      published: 'publish away null',
      summary: 'Away',
    ),
    (
      name: 'Done saves the typed text',
      act: (editor) async {
        await editor.type('Gym');
        await editor.pressDone();
        await editor.tester.pumpAndSettle();
      },
      published: 'publish away Gym',
      summary: 'Away · Gym',
    ),
  ];
  for (final testCase in cases) {
    testWidgets('${testCase.name} and closes', (t) => _publishes(t, testCase));
  }
  for (final twice in _savingTwice()) {
    testWidgets('${twice.name} saves once', (t) => _savesOnce(t, twice.act));
  }
  testWidgets('a save after opening again waits', _waitsForRunningSave);
}

void _failureTests() {
  for (final failure in _openFailures()) {
    testWidgets(
      '${failure.name} keeps the editor open and usable',
      (t) => _failsWhileOpen(t, failure),
    );
  }
  for (final leaving in _leavingDuringSave()) {
    testWidgets(leaving.name, (t) => _leavesDuringSave(t, leaving));
  }
  testWidgets('a page opened during a save stays on top', _keepsRouteOnTop);
  testWidgets('a failed request puts the status back', _restoresAfterFailure);
  testWidgets('an unexpected failure is shown', _unexpectedFailure);
  testWidgets('a failed load offers Retry, which reads again', _retriesLoad);
  testWidgets('a failed reload keeps the shown status', _keepsShownStatus);
}

List<OpenFailureCase> _openFailures() => [
  (
    name: 'a refused rule',
    fail: (repository) => repository.isRuleRefused = true,
    pick: 'Do not disturb',
    shown: 'Could not change',
    picked: StatusPreset.away,
  ),
  (
    name: 'a failed preset save',
    fail: (repository) => repository.isPresetSaveFailing = true,
    pick: 'On holiday',
    shown: 'Could not save your status.',
    picked: StatusPreset.onHoliday,
  ),
];

List<LeaveCase> _leavingDuringSave() => [
  (
    name: 'closing during a save leaves the page below',
    holdSave: (repository) => repository.presetGate = Completer<void>(),
    pick: null,
    leave: (editor) => editor.close(),
    entry: findsOneWidget,
    published: 1,
    shown: null,
  ),
  (
    name: 'a refused rule after closing the editor says so',
    holdSave: (repository) {
      repository.isRuleRefused = true;
      return repository.ruleGate = Completer<void>();
    },
    pick: 'Do not disturb',
    leave: (editor) => editor.close(),
    entry: findsOneWidget,
    published: 0,
    shown: 'Could not change',
  ),
  (
    name: 'a failed preset save after closing the editor says so',
    holdSave: (repository) {
      repository.isPresetSaveFailing = true;
      return repository.presetGate = Completer<void>();
    },
    pick: null,
    leave: (editor) => editor.close(),
    entry: findsOneWidget,
    published: 0,
    shown: 'Could not save your status.',
  ),
  (
    name: 'an unexpected failure after closing the editor says so',
    holdSave: (repository) {
      repository.unexpectedPresetFailure = const FormatException('bug');
      return repository.presetGate = Completer<void>();
    },
    pick: null,
    leave: (editor) => editor.close(),
    entry: findsOneWidget,
    published: 0,
    shown: 'Could not save your status.',
  ),
  (
    name: 'a failure after the app is gone shows nothing',
    holdSave: (repository) {
      repository.isPresetSaveFailing = true;
      return repository.presetGate = Completer<void>();
    },
    pick: null,
    leave: (editor) => editor.tester.pumpWidget(const SizedBox()),
    entry: findsNothing,
    published: 0,
    shown: null,
  ),
];

void _freshStatusTests() {
  final reopens = <ReopenCase>[
    (
      name: 'opening again reads the status again',
      before: (_) {},
      between: (repository) => repository.message = 'Gym',
      shown: 'Gym',
    ),
    (
      name: 'opening again after a failed load reads again',
      before: (repository) => repository.isReadFailing = true,
      between: (repository) => repository.isReadFailing = false,
      shown: 'Lunch',
    ),
  ];
  for (final reopen in reopens) {
    testWidgets(reopen.name, (t) => _reopens(t, reopen));
  }
  final changes = <OutsideChangeCase>[
    (name: 'fills the untouched text', typed: null, shown: 'Gym'),
    (name: 'keeps the typed text', typed: 'Draft', shown: 'Draft'),
  ];
  for (final change in changes) {
    testWidgets(
      'a change from elsewhere ${change.name}',
      (t) => _followsOutsideChange(t, change),
    );
  }
}

Future<void> _opens(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  await editor.open();

  expect(find.widgetWithText(TextField, 'Lunch'), findsOneWidget);
  expect(editor.pickedPreset, StatusPreset.away);
  for (final label in _presetLabels) {
    final choice = find.widgetWithText(RadioListTile<StatusPreset>, label);
    expect(choice, findsOneWidget);
  }
}

const _presetLabels = [
  'Available',
  'Away',
  'Do not disturb',
  'On holiday',
  'Offline',
];

Future<void> _showsSpinner(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  final reading = editor.repository.readGate = Completer<void>();
  await editor.showEntry();

  await tester.tap(find.text('Set my status'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  final spinner = tester.widget<CenterLoadingIndicator>(
    find.byType(CenterLoadingIndicator),
  );
  expect(spinner.size, TwakeProgressIndicatorSize.large);

  reading.complete();
  await tester.pumpAndSettle();
  expect(find.widgetWithText(TextField, 'Lunch'), findsOneWidget);
}

Future<void> _entryWithoutStatus(
  WidgetTester tester,
  RepositorySetup setup,
) async {
  final editor = StatusEditor(tester);
  setup(editor.repository);

  await editor.showEntry();

  expect(find.byIcon(Icons.emoji_emotions), findsOneWidget);
  expect(find.textContaining('Away'), findsNothing);
  editor.repository.readGate?.complete();
}

Future<void> _sharesHeader(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  await editor.open();

  final header = find.byType(TwakeAppBar);
  expect(
    find.descendant(of: header, matching: find.text('My status')),
    findsOneWidget,
  );
  expect(
    find.descendant(of: header, matching: find.byType(CloseButton)),
    findsOneWidget,
  );
}

Future<void> _isSettingsRow(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  await editor.showEntry();
  final row = find.byType(SettingsItemBuilder);
  final textStart = tester.getTopLeft(find.text('Set my status')).dx;

  expect(
    find.descendant(of: row, matching: find.text('Away · Lunch')),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: row,
      matching: find.byIcon(Icons.chevron_right_outlined),
    ),
    findsOneWidget,
  );

  editor.repository.preset = StatusPreset.doNotDisturb;
  editor.repository.isDoNotDisturbOn = true;
  await editor.changeOnServer('Lunch');

  expect(find.text('Do not disturb · Lunch'), findsOneWidget);
  expect(tester.getTopLeft(find.text('Set my status')).dx, textStart);
}

Future<void> _showsBadgeMoon(WidgetTester tester) async {
  await StatusEditor(tester).open();

  final moon = tester.widget<Icon>(find.byIcon(Icons.bedtime));
  expect(moon.color, LinagoraPresenceBadgeStyle.material().doNotDisturbColor);
}

class LargeSizesBarelyScale extends TextScaler {
  const LargeSizesBarelyScale(this.textScaleFactor);

  @override
  final double textScaleFactor;

  @override
  double scale(double fontSize) =>
      fontSize < 30 ? fontSize * textScaleFactor : fontSize;
}

Future<void> _growsWithText(WidgetTester tester, double scale) async {
  final editor = StatusEditor(tester);
  await editor.showEntry(textScaler: LargeSizesBarelyScale(scale));

  final row = tester.getRect(find.byType(SettingsItemBuilder));
  final title = tester.getRect(find.text('Set my status'));
  final summary = tester.getRect(find.text('Away · Lunch'));
  expect(title.top, greaterThanOrEqualTo(row.top));
  expect(summary.bottom, lessThanOrEqualTo(row.bottom));
}

Future<void> _worksOnNarrowPhone(WidgetTester tester, double scale) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final editor = StatusEditor(tester);
  await editor.showEntry(width: 360);

  await editor.tapAndSettle('Set my status');
  await editor.close();
  expect(editor.isOpen, isFalse);

  await editor.tapAndSettle('Set my status');
  await editor.tapAndSettle('Away');
  await tester.scrollUntilVisible(
    find.text('Save'),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await editor.tapAndSettle('Save');

  expect(editor.isOpen, isFalse);
  expect(editor.publishCount, 1);
}

Future<void> _hidesEntry(WidgetTester tester) async {
  await StatusEditor(tester).showEntry(userId: null);

  expect(find.text('Set my status'), findsNothing);
}

Future<void> _noSummary(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  editor.repository
    ..preset = StatusPreset.available
    ..message = null;

  await editor.showEntry();

  expect(find.text('Set my status'), findsOneWidget);
  expect(find.text('Available'), findsNothing);
}

Future<void> _limitsText(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  await editor.open();
  expect(find.text('5/60'), findsNothing);

  await editor.type('a' * 80);
  await tester.pump();

  expect(find.widgetWithText(TextField, 'a' * 60), findsOneWidget);
  expect(find.text('60/60'), findsOneWidget);
}

Future<void> _closesUnchanged(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  await editor.open();
  await tester.tap(find.text('Offline'));
  await editor.type('Draft');

  await editor.close();

  expect(editor.repository.calls, isEmpty);
  expect(editor.repository.preset, StatusPreset.away);
  expect(editor.repository.message, 'Lunch');
  expect(find.text('Away · Lunch'), findsOneWidget);
}

Future<void> _clearDisabled(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  editor.repository.message = null;

  await editor.open();

  expect(editor.isEnabled('Clear'), isFalse);
  expect(editor.isEnabled('Save'), isTrue);
}

Future<void> _publishes(WidgetTester tester, PublishCase testCase) async {
  final editor = StatusEditor(tester);
  await editor.open();

  await testCase.act(editor);

  expect(editor.isOpen, isFalse);
  expect(editor.repository.calls.last, testCase.published);
  expect(find.text(testCase.summary), findsOneWidget);
}

Future<void> _savesOnce(WidgetTester tester, EditorAction saveTwice) async {
  final editor = StatusEditor(tester);
  final storing = editor.repository.presetGate = Completer<void>();
  await editor.open();

  await saveTwice(editor);
  storing.complete();
  await tester.pumpAndSettle();

  expect(editor.publishCount, 1);
}

Future<void> _waitsForRunningSave(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  final running = editor.repository.publishGate = Completer<void>();
  await editor.open();
  await editor.tapAndSettle('Save');
  await editor.tapAndSettle('Set my status');
  await tester.tap(find.text('On holiday'));

  await editor.tapAndSettle('Save');
  expect(editor.publishCount, 1);
  expect(editor.isOpen, isTrue);
  expect(editor.isEnabled('Save'), isFalse);

  running.complete();
  await tester.pumpAndSettle();
  expect(editor.publishCount, 2);
  expect(editor.isOpen, isFalse);
  expect(editor.repository.calls.last, 'publish onHoliday Lunch');
}

Future<void> _failsWhileOpen(
  WidgetTester tester,
  OpenFailureCase failure,
) async {
  final editor = StatusEditor(tester);
  failure.fail(editor.repository);
  await editor.open();
  await tester.tap(find.text(failure.pick));

  await editor.tapAndSettle('Save');

  expect(editor.isOpen, isTrue);
  expect(find.textContaining(failure.shown), findsOneWidget);
  expect(editor.pickedPreset, failure.picked);
  expect(editor.isEnabled('Save'), isTrue);
  expect(editor.publishCount, 0);
}

Future<void> _leavesDuringSave(WidgetTester tester, LeaveCase leaving) async {
  final editor = StatusEditor(tester);
  final saving = leaving.holdSave(editor.repository);
  await editor.open();
  if (leaving.pick case final preset?) await tester.tap(find.text(preset));
  await tester.tap(find.text('Save'));
  await tester.pump();

  await leaving.leave(editor);
  saving.complete();
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull);
  expect(find.byType(OwnStatusEntry), leaving.entry);
  expect(editor.publishCount, leaving.published);
  if (leaving.shown case final text?) {
    expect(find.textContaining(text), findsOneWidget);
  }
}

Future<void> _keepsRouteOnTop(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  final saving = editor.repository.presetGate = Completer<void>();
  await editor.open();
  await tester.tap(find.text('Save'));
  await tester.pump();
  final navigator = Navigator.of(
    tester.element(find.byType(MyStatusPage)),
    rootNavigator: true,
  );
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const Text('Other page')),
    ),
  );
  await tester.pumpAndSettle();

  saving.complete();
  await tester.pumpAndSettle();

  expect(find.text('Other page'), findsOneWidget);
  expect(find.byType(MyStatusPage, skipOffstage: false), findsNothing);
  expect(editor.publishCount, 1);
}

Future<void> _restoresAfterFailure(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  editor.repository.isPublishFailing = true;
  await editor.open();
  await tester.tap(find.text('On holiday'));
  await editor.type('Beach');

  await editor.tapAndSettle('Save');

  expect(editor.isOpen, isFalse);
  expect(find.text('Could not save your status.'), findsOneWidget);
  expect(find.text('Away · Lunch'), findsOneWidget);
  expect(editor.repository.preset, StatusPreset.away);
}

Future<void> _unexpectedFailure(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  editor.repository.unexpectedPublishFailure = const FormatException('Beach');
  final publishing = editor.repository.publishGate = Completer<void>();
  await editor.open();
  await editor.type('Beach');

  await editor.tapAndSettle('Save');
  expect(editor.isOpen, isFalse);
  publishing.complete();
  await tester.pumpAndSettle();

  expect(find.text('Could not save your status.'), findsOneWidget);
  expect(find.text('Away · Lunch'), findsOneWidget);
}

Future<void> _retriesLoad(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  editor.repository.isReadFailing = true;
  await editor.open();

  expect(find.text('Could not load your status.'), findsOneWidget);

  editor.repository.isReadFailing = false;
  final reading = editor.repository.readGate = Completer<void>();
  await tester.tap(find.text('Retry'));
  await tester.pump();
  expect(find.byType(CircularProgressIndicator), findsOneWidget);
  expect(find.text('Retry'), findsNothing);
  reading.complete();
  await tester.pumpAndSettle();

  expect(find.widgetWithText(TextField, 'Lunch'), findsOneWidget);
  await editor.changeOnServer('From the web');
  expect(find.widgetWithText(TextField, 'From the web'), findsOneWidget);
}

Future<void> _keepsShownStatus(WidgetTester tester) async {
  final editor = StatusEditor(tester);
  await editor.open();
  editor.repository.isReadFailing = true;

  editor.container.invalidate(ownStatusControllerProvider('@alice:s'));
  await tester.pumpAndSettle();

  expect(find.widgetWithText(TextField, 'Lunch'), findsOneWidget);
  expect(find.text('Retry'), findsNothing);
}

Future<void> _reopens(WidgetTester tester, ReopenCase reopen) async {
  final editor = StatusEditor(tester);
  reopen.before(editor.repository);
  await editor.open();
  await editor.close();
  reopen.between(editor.repository);

  await editor.tapAndSettle('Set my status');

  expect(find.widgetWithText(TextField, reopen.shown), findsOneWidget);
}

Future<void> _followsOutsideChange(
  WidgetTester tester,
  OutsideChangeCase change,
) async {
  final editor = StatusEditor(tester);
  await editor.open();
  if (change.typed case final typed?) await editor.type(typed);

  await editor.changeOnServer('Gym');

  expect(find.widgetWithText(TextField, change.shown), findsOneWidget);
}
