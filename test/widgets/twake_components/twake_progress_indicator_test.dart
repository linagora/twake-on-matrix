import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

const _primary = Color(0xFF0A84FF);

Future<void> _pump(
  WidgetTester tester,
  Widget indicator, {
  TargetPlatform platform = TargetPlatform.android,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        platform: platform,
        colorScheme: const ColorScheme.light(primary: _primary),
      ),
      home: Scaffold(body: Center(child: indicator)),
    ),
  );
}

void main() {
  testWidgets('sizes small, medium and large at 16, 24 and 32', (tester) async {
    for (final size in TwakeProgressIndicatorSize.values) {
      await _pump(tester, TwakeProgressIndicator(size: size));
      expect(
        tester.getSize(find.byType(TwakeProgressIndicator)),
        Size.square(size.dimension),
      );
    }
    expect(TwakeProgressIndicatorSize.values.map((size) => size.dimension), [
      16,
      24,
      32,
    ]);
  });

  testWidgets('is a 2-stroke primary ring off Apple platforms', (tester) async {
    await _pump(tester, const TwakeProgressIndicator());

    final ring = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(ring.value, isNull);
    expect(ring.strokeWidth, 2);
    expect(ring.color, _primary);
    expect(find.byType(CupertinoActivityIndicator), findsNothing);
  });

  testWidgets('is the iOS activity indicator on iOS', (tester) async {
    await _pump(
      tester,
      const TwakeProgressIndicator(size: TwakeProgressIndicatorSize.large),
      platform: TargetPlatform.iOS,
    );

    final spinner = tester.widget<CupertinoActivityIndicator>(
      find.byType(CupertinoActivityIndicator),
    );
    expect(spinner.radius, 16);
    expect(spinner.color, _primary);
  });

  testWidgets('is a ring of the same size around a center, even on iOS', (
    tester,
  ) async {
    const center = SizedBox.square(key: ValueKey('center'), dimension: 20);
    await _pump(
      tester,
      const TwakeProgressIndicator(
        size: TwakeProgressIndicatorSize.large,
        center: center,
      ),
      platform: TargetPlatform.iOS,
    );

    final ring = find.byType(CircularProgressIndicator);
    expect(find.byType(CupertinoActivityIndicator), findsNothing);
    expect(tester.getSize(ring), const Size.square(32));
    expect(tester.getSize(find.byWidget(center)), const Size.square(20));
    expect(tester.getCenter(find.byWidget(center)), tester.getCenter(ring));
  });

  testWidgets('stays a ring with a track when determinate, even on iOS', (
    tester,
  ) async {
    await _pump(
      tester,
      const TwakeProgressIndicator(value: 0.4),
      platform: TargetPlatform.iOS,
    );

    final ring = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(ring.value, 0.4);
    expect(ring.backgroundColor, _primary.withValues(alpha: 0.16));
  });

  testWidgets('paints on-primary over a filled surface', (tester) async {
    await _pump(tester, const TwakeProgressIndicator(onFilled: true));

    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .color,
      Colors.white,
    );
  });

  testWidgets('reads its label and percentage', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const TwakeProgressIndicator(value: 0.62, semanticsLabel: 'Uploading'),
    );

    expect(
      tester.getSemantics(find.byType(TwakeProgressIndicator)),
      containsSemantics(label: 'Uploading', value: '62%'),
    );
    handle.dispose();
  });

  test('rejects a value outside 0 to 1', () {
    expect(
      () => TwakeProgressIndicator(value: 1.5),
      throwsA(isA<AssertionError>()),
    );
  });
}
