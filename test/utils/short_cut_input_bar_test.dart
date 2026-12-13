import 'package:twake_chat/pages/chat/input_bar/input_bar_shortcut.dart';
import 'package:twake_chat/presentation/extensions/text_editting_controller_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<String>> _pumpComposer(WidgetTester tester) async {
  final sent = <String>[];
  final controller = TextEditingController(text: 'Hello');
  final scrollController = ScrollController();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          controller: scrollController,
          child: InputBarShortcuts(
            scrollController: scrollController,
            controller: controller,
            onEnter: sent.add,
            child: TextField(controller: controller, maxLines: null),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byType(TextField));
  await tester.pump();
  return sent;
}

void main() {
  group('Enter key in the composer', () {
    testWidgets(
      'on a phone, Enter never sends the message',
      (tester) async {
        final sent = await _pumpComposer(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 200));

        expect(sent, isEmpty);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets(
      'on a phone, Return adds a new line in the multiline field',
      (tester) async {
        final sent = await _pumpComposer(tester);

        // Return reaches the field as a key event, and the keyboard then
        // inserts the new line through the text input channel.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.enterText(find.byType(TextField), 'Hello\n');
        await tester.pump(const Duration(milliseconds: 200));

        expect(sent, isEmpty);
        expect(find.text('Hello\n'), findsOneWidget);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets(
      'on desktop, Enter sends the message once',
      (tester) async {
        final sent = await _pumpComposer(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 200));

        expect(sent, ['Hello']);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }),
    );

    testWidgets(
      'on desktop, Shift+Enter adds a new line and does not send',
      (tester) async {
        final sent = await _pumpComposer(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump(const Duration(milliseconds: 300));

        expect(sent, isEmpty);
        expect(find.text('Hello\n'), findsOneWidget);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }),
    );
  });

  group('addNewLine function', () {
    group('when input text have no selection', () {
      test('when cursor at the beginning', () {
        final textEditingController = TextEditingController();
        textEditingController.text = 'Hello World';
        _selectText(textEditingController, start: 0, end: 0);

        textEditingController.addNewLine();

        expect(textEditingController.text, equals('\nHello World'));
      });

      test('when cursor at the middle', () {
        final textEditingController = TextEditingController();
        textEditingController.text = 'Hello World';
        _selectText(textEditingController, start: 6, end: 6);

        textEditingController.addNewLine();

        expect(textEditingController.text, equals('Hello \nWorld'));
      });

      test('when cursor at the end', () {
        final textEditingController = TextEditingController();
        textEditingController.text = 'Hello World';
        _selectText(textEditingController, start: 11, end: 11);

        textEditingController.addNewLine();

        expect(textEditingController.text, equals('Hello World\n'));
      });
    });

    group('when input text have selection', () {
      test('when selection at the beginning with 5 characters', () {
        final textEditingController = TextEditingController();
        textEditingController.text = 'Hello World';
        _selectText(textEditingController, start: 0, end: 5);

        textEditingController.addNewLine();

        expect(textEditingController.text, equals('\n World'));
      });

      test('when selection at the middle', () {
        final textEditingController = TextEditingController();
        textEditingController.text = 'HelloWorld';
        _selectText(textEditingController, start: 6, end: 9);

        textEditingController.addNewLine();

        expect(textEditingController.text, equals('HelloW\nd'));
      });

      test('when selection at the end', () {
        final textEditingController = TextEditingController();
        textEditingController.text = 'Hello World';
        _selectText(textEditingController, start: 9, end: 11);

        textEditingController.addNewLine();

        expect(textEditingController.text, equals('Hello Wor\n'));
      });
    });
  });
}

void _selectText(
  TextEditingController textEditingController, {
  required int start,
  required int end,
}) {
  textEditingController.selection = TextSelection(
    baseOffset: start,
    extentOffset: end,
  );
}
