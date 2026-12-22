import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';

Future<List<String>> _buttonNames(
  WidgetTester tester,
  AudioRecordState state, {
  String text = '',
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: Center(
          child: ChatInputRowSendBtn(
            inputText: ValueNotifier(text),
            onTap: () {},
            audioRecordStateNotifier: ValueNotifier(state),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final names = <String>[];
  final icons = find.byType(SvgPicture);
  for (var i = 0; i < icons.evaluate().length; i++) {
    final node = tester.getSemantics(icons.at(i));
    expect(node, containsSemantics(isButton: true, hasTapAction: true));
    names.add(node.label);
  }
  return names;
}

void main() {
  testWidgets('the send button has a name', (tester) async {
    final handle = tester.ensureSemantics();
    final names = await _buttonNames(
      tester,
      AudioRecordState.initial,
      text: 'Hello',
    );

    expect(names, ['Send']);
    handle.dispose();
  });

  testWidgets('the desktop record button has a name', (tester) async {
    final handle = tester.ensureSemantics();
    final names = await _buttonNames(tester, AudioRecordState.initial);

    expect(names, hasLength(1));
    expect(names.single, isNotEmpty);
    handle.dispose();
  });

  testWidgets('while recording on desktop, delete and send have distinct '
      'names', (tester) async {
    final handle = tester.ensureSemantics();
    final names = await _buttonNames(tester, AudioRecordState.recording);

    expect(names, hasLength(2));
    expect(names, everyElement(isNotEmpty));
    expect(names.toSet(), hasLength(2));
    handle.dispose();
  });
}
