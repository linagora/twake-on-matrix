// The name of a shared file comes from the event, so its sender controls it:
// it must not lead out of the folder share_plus writes it to.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';

const _share = MethodChannel('dev.fluttercommunity.plus/share');
const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  late Directory temp;
  late Completer<List<String>> shared;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('share_test');
    shared = Completer();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      _pathProvider,
      (call) async => temp.path,
    );
    messenger.setMockMethodCallHandler(_share, (call) async {
      final arguments = call.arguments as Map<Object?, Object?>;
      shared.complete((arguments['paths'] as List).cast<String>());
      return 'dev.fluttercommunity.plus/share/unavailable';
    });
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Future<String> sharedPath(WidgetTester tester, String name) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    );
    final paths = await tester.runAsync(() {
      MatrixFile(
        bytes: Uint8List(1),
        name: name,
        mimeType: 'audio/mpeg',
      ).share(context);
      return shared.future.timeout(const Duration(seconds: 5));
    });
    return paths!.single;
  }

  testWidgets('keeps a plain file name', (tester) async {
    expect(await sharedPath(tester, 'song.mp3'), endsWith('/song.mp3'));
  });

  testWidgets('drops the folders of ../../x.mp3', (tester) async {
    final path = await sharedPath(tester, '../../x.mp3');
    expect(path, endsWith('/x.mp3'));
    expect(path, isNot(contains('..')));
  });

  testWidgets('drops the folder of a/b.mp3', (tester) async {
    expect(await sharedPath(tester, 'a/b.mp3'), endsWith('/b.mp3'));
  });

  testWidgets('names a file called ..', (tester) async {
    expect(await sharedPath(tester, '..'), endsWith('/file'));
  });

  testWidgets('names a file called only backslashes', (tester) async {
    expect(await sharedPath(tester, r'\\'), endsWith('/file'));
  });
}
