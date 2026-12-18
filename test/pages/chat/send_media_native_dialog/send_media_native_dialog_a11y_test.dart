import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/send_media_native_dialog/send_media_native_dialog.dart';

import '../../../utils/accessible_name.dart';

// No file path: the preview shows a placeholder, so no disk or Matrix client
// is needed to look at the controls.
List<FileInfo> _files(int count) => [
  for (var i = 1; i <= count; i++) FileInfo('photo$i.jpg'),
];

Future<void> _pump(WidgetTester tester, int count) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: SendMediaNativeDialog(files: _files(count)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the close control is named "Close preview" and is a button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, 1);

    final close = byAccessibleName('Close preview');
    expect(close, findsOneWidget);
    expect(isActivatableButton(close.evaluate().single), isTrue);
    handle.dispose();
  });

  testWidgets(
    'with one file, the remove control is named "Remove attachment"',
    (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, 1);

      expect(byAccessibleName('Remove attachment'), findsOneWidget);
      handle.dispose();
    },
  );

  testWidgets('with two files, the remove control says which one it removes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, 2);

    expect(byAccessibleName('Remove attachment 1 of 2'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(byAccessibleName('Remove attachment 2 of 2'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('closing and removing never share a name', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, 2);

    expect(byAccessibleName('Close preview'), findsOneWidget);
    expect(byAccessibleName(RegExp('^Remove attachment')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('activating the named remove control removes only the shown '
      'file', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, 2);

    tester.semantics.tap(byAccessibleName('Remove attachment 1 of 2'));
    await tester.pumpAndSettle();

    expect(byAccessibleName('Remove attachment'), findsOneWidget);
    expect(find.text('1/2'), findsNothing);
    handle.dispose();
  });

  testWidgets('the named controls are at least 48 logical pixels, the labeled '
      'tap target size', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, 2);

    for (final label in ['Close preview', 'Remove attachment 1 of 2']) {
      final rect = byAccessibleName(label).evaluate().single.rect;
      expect(rect.width, greaterThanOrEqualTo(48), reason: label);
      expect(rect.height, greaterThanOrEqualTo(48), reason: label);
    }
    handle.dispose();
  });
}
