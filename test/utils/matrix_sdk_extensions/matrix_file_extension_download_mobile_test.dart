import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

Future<BuildContext> _pumpHost(WidgetTester tester) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (ctx) {
            context = ctx;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return context;
}

void main() {
  const channel = MethodChannel('gal');
  late List<MethodCall> calls;

  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDownAll(GetIt.instance.reset);

  setUp(() => calls = []);

  Future<L10n> download(
    WidgetTester tester,
    MatrixFile file, {
    PlatformException? error,
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      if (error != null) throw error;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final context = await _pumpHost(tester);
    await file.downloadImageInMobile(context);
    await tester.pump();
    return L10n.of(context)!;
  }

  final bytes = Uint8List.fromList([1, 2, 3, 4]);

  testWidgets('an image goes to the gallery without a doubled extension', (
    tester,
  ) async {
    final l10n = await download(
      tester,
      MatrixFile(bytes: bytes, name: 'cat.jpg', mimeType: 'image/jpeg'),
    );

    final saved = calls.singleWhere((call) => call.method == 'putImageBytes');
    expect(saved.arguments['name'], 'cat');
    expect(saved.arguments['bytes'], bytes);
    expect(find.text(l10n.downloadImageSuccess), findsOneWidget);
  });

  testWidgets('a file that is not an image is refused with the error message', (
    tester,
  ) async {
    final l10n = await download(
      tester,
      MatrixFile(bytes: bytes, name: 'a.pdf', mimeType: 'application/pdf'),
    );

    expect(calls, isEmpty);
    expect(find.text(l10n.downloadImageError), findsOneWidget);
  });

  testWidgets('a gallery failure shows the error message', (tester) async {
    final l10n = await download(
      tester,
      MatrixFile(bytes: bytes, name: 'cat.jpg', mimeType: 'image/jpeg'),
      error: PlatformException(code: 'ACCESS_DENIED'),
    );

    expect(find.text(l10n.downloadImageError), findsOneWidget);
  });
}
