import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_input_row.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';

import '../../utils/app_theme.dart';

class _InputRow {
  _InputRow(this.tester);

  final WidgetTester tester;
  final inputText = ValueNotifier('hello');
  final audioRecordState = ValueNotifier(AudioRecordState.initial);
  final recordDuration = ValueNotifier(0);
  final focusSuggestionController = FocusSuggestionController();

  Future<void> pump({required bool isSending, ThemeData? theme}) =>
      tester.pumpWidget(
        MaterialApp(
          theme:
              theme ??
              ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: DraftChatInputRow(
              onSendFileClick: (_) {},
              inputText: inputText,
              onInputBarSubmitted: () {},
              isSending: isSending,
              onEmojiAction: (_) {},
              typeAheadKey: const ValueKey('draft-input-row-test'),
              onInputBarChanged: (_) {},
              textEditingController: TextEditingController(text: 'hello'),
              focusSuggestionController: focusSuggestionController,
              audioRecordStateNotifier: audioRecordState,
              recordDurationWebNotifier: recordDuration,
            ),
          ),
        ),
      );

  ValueNotifier<bool> get sendingNotifier => tester
      .widget<ChatInputRowSendBtn>(find.byType(ChatInputRowSendBtn))
      .sendingNotifier!;

  bool get showsSpinner =>
      find.byType(CupertinoActivityIndicator).evaluate().isNotEmpty;

  bool get showsSendButton => find.byTooltip('Send').evaluate().isNotEmpty;
}

Future<_InputRow> _open(
  WidgetTester tester, {
  required bool isSending,
  ThemeData? theme,
}) async {
  getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
  getIt.registerSingleton(const SearchEngine());
  addTearDown(getIt.reset);
  final row = _InputRow(tester);
  await row.pump(isSending: isSending, theme: theme);
  return row;
}

void main() {
  testWidgets('the send button follows isSending through one notifier', (
    tester,
  ) async {
    final row = await _open(tester, isSending: false);
    final notifier = row.sendingNotifier;
    expect(row.showsSendButton, isTrue);
    expect(row.showsSpinner, isFalse);

    await row.pump(isSending: true);

    expect(row.sendingNotifier, same(notifier));
    expect(notifier.value, isTrue);
    expect(row.showsSendButton, isFalse);
    expect(row.showsSpinner, isTrue);

    await row.pump(isSending: false);

    expect(row.sendingNotifier, same(notifier));
    expect(row.showsSendButton, isTrue);
    expect(row.showsSpinner, isFalse);
  });

  testWidgets('a row that starts while sending shows the spinner', (
    tester,
  ) async {
    final row = await _open(tester, isSending: true);

    expect(row.sendingNotifier.value, isTrue);
    expect(row.showsSpinner, isTrue);
    expect(row.showsSendButton, isFalse);
  });

  testWidgets('removing the row disposes its sending notifier', (tester) async {
    final row = await _open(tester, isSending: false);
    final notifier = row.sendingNotifier;

    await tester.pumpWidget(const SizedBox());

    expect(() => notifier.addListener(() {}), throwsFlutterError);
  });

  testWidgets('the field of the dark theme leaves the frame visible', (
    tester,
  ) async {
    addTearDown(getIt.reset);
    final theme = await appThemeOf(tester, Brightness.dark);
    await getIt.reset();

    await _open(tester, isSending: false, theme: theme);

    final field = tester.widget<InputDecorator>(find.byType(InputDecorator));
    expect(field.decoration.filled, isFalse);
  });
}
