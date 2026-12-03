import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/extension/build_context_extension.dart';

Future<({int? width, int? height})> _coverCacheSize(
  WidgetTester tester, {
  required Size? source,
  required Size box,
  double devicePixelRatio = 3,
}) async {
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);
  late ({int? width, int? height}) result;
  await tester.pumpWidget(
    Builder(
      builder: (context) {
        result = context.getCoverCacheSize(source: source, box: box);
        return const SizedBox();
      },
    ),
  );
  return result;
}

const _extremeAndNearSquareSources = [
  Size(4000, 1000),
  Size(1000, 4000),
  Size(1200, 1300),
  Size(1300, 1200),
];

Future<void> _expectCoversBoxAtDpr3(
  WidgetTester tester,
  Size source,
  Size box,
) async {
  final size = await _coverCacheSize(tester, source: source, box: box);
  final scale = size.width != null
      ? size.width! / source.width
      : size.height! / source.height;

  expect(source.width * scale, greaterThanOrEqualTo(box.width * 3));
  expect(source.height * scale, greaterThanOrEqualTo(box.height * 3));
}

void main() {
  group('getCoverCacheSize', () {
    testWidgets('bounds the height of a landscape image', (tester) async {
      final size = await _coverCacheSize(
        tester,
        source: const Size(4000, 3000),
        box: const Size(40, 42),
      );

      expect(size, (width: null, height: 126));
    });

    testWidgets('bounds the width of a portrait image', (tester) async {
      final size = await _coverCacheSize(
        tester,
        source: const Size(3000, 4000),
        box: const Size(120, 100),
      );

      expect(size, (width: 360, height: null));
    });

    testWidgets('bounds the height of a square image', (tester) async {
      final size = await _coverCacheSize(
        tester,
        source: const Size(500, 500),
        box: const Size(130, 130),
        devicePixelRatio: 2.75,
      );

      expect(size, (width: null, height: 358));
    });

    testWidgets('never decodes the covered box below its physical size', (
      tester,
    ) async {
      for (final source in _extremeAndNearSquareSources) {
        await _expectCoversBoxAtDpr3(tester, source, const Size(40, 42));
      }
    });

    testWidgets('keeps the full decode when the resolution is unknown', (
      tester,
    ) async {
      for (final source in const [null, Size.zero, Size(0, 300)]) {
        final size = await _coverCacheSize(
          tester,
          source: source,
          box: const Size(40, 42),
        );

        expect(size, (width: null, height: null));
      }
    });

    testWidgets('keeps the full decode in an unbounded or empty box', (
      tester,
    ) async {
      for (final box in const [Size(40, double.infinity), Size.zero]) {
        final size = await _coverCacheSize(
          tester,
          source: const Size(4000, 3000),
          box: box,
        );

        expect(size, (width: null, height: null));
      }
    });
  });
}
