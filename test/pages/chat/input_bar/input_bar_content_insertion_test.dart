import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

void main() {
  late List<MatrixFile> pasted;

  setUp(() => pasted = []);

  Future<void> pumpInputBar(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        localizationsDelegates: L10n.localizationsDelegates,
        home: Scaffold(
          body: InputBar(
            controller: TextEditingController(),
            focusSuggestionController: FocusSuggestionController(),
            onPasteImages: pasted.addAll,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.idle();
  }

  Future<void> insertContent(
    WidgetTester tester,
    Map<String, dynamic> content,
  ) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/textinput',
    const JSONMessageCodec().encodeMessage(<String, dynamic>{
      'args': <dynamic>[-1, 'TextInputAction.commitContent', content],
      'method': 'TextInputClient.performAction',
    }),
    (_) {},
  );

  testWidgets('an image from the keyboard reaches onPasteImages', (
    tester,
  ) async {
    await pumpInputBar(tester);

    await insertContent(tester, {
      'mimeType': 'image/png',
      'data': [1, 2, 3],
      'uri': 'content://keyboard/image.png',
    });
    await tester.pump(const Duration(seconds: 1));

    expect(pasted, hasLength(1));
    expect(pasted.single, isA<MatrixImageFile>());
    expect(pasted.single.mimeType, 'image/png');
    expect(pasted.single.bytes, [1, 2, 3]);
  });

  group('on iOS', () {
    setUp(() => PlatformInfos.isTestingForIOS = true);
    tearDown(() => PlatformInfos.isTestingForIOS = false);

    testWidgets('an image handed over as a file is read, then deleted', (
      tester,
    ) async {
      final directory = Directory.systemTemp.createTempSync();
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File('${directory.path}/image')..writeAsBytesSync([1, 2, 3]);
      await pumpInputBar(tester);

      await tester.runAsync(() async {
        await insertContent(tester, {
          'mimeType': 'image/jpeg',
          'uri': file.uri.toString(),
        });
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump(const Duration(seconds: 1));

      expect(pasted.single.mimeType, 'image/jpeg');
      expect(pasted.single.bytes, [1, 2, 3]);
      expect(file.existsSync(), isFalse);
    });

    testWidgets('a file that cannot be read shows an error', (tester) async {
      getIt.registerSingleton(ResponsiveUtils());
      addTearDown(getIt.reset);
      await pumpInputBar(tester);

      await tester.runAsync(() async {
        await insertContent(tester, {
          'mimeType': 'image/jpeg',
          'uri': 'file:///missing-image',
        });
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();

      final context = tester.element(find.byType(InputBar));
      expect(find.text(L10n.of(context)!.pasteImageFailed), findsOneWidget);
      expect(pasted, isEmpty);
      await tester.pump(const Duration(seconds: 10));
    });
  });
}
