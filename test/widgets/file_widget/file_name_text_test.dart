import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/widgets/file_widget/base_file_tile_widget.dart';

void main() {
  testWidgets('a file name follows the text scale around it', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.15;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: const Scaffold(body: FileNameText(filename: 'sample-notes.txt')),
      ),
    );

    final richText = tester.widget<RichText>(
      find.descendant(
        of: find.byType(FileNameText),
        matching: find.byType(RichText),
      ),
    );
    expect(richText.textScaler.scale(17), closeTo(19.55, 1e-9));
  });
}
