import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton.dart';

const _row = Row(
  children: [
    Bone.circle(size: 48),
    SizedBox(width: 12),
    Expanded(child: Bone(height: 12)),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  Widget skeleton, {
  bool still = false,
  Brightness brightness = Brightness.light,
}) {
  return tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: MaterialApp(
        home: Builder(
          builder: (context) => Theme(
            data: TwakeThemes.buildTheme(context, brightness),
            child: Scaffold(
              body: Padding(padding: const EdgeInsets.all(16), child: skeleton),
            ),
          ),
        ),
      ),
    ),
  );
}

PaintingEffect? _effect(WidgetTester tester) => tester
    .widget<Skeletonizer>(find.byWidgetPredicate((w) => w is Skeletonizer))
    .effect;

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'sweeps the ${brightness.name} theme bone colours every 1.5 s',
      (tester) async {
        await _pump(
          tester,
          const TwakeSkeleton(child: _row),
          brightness: brightness,
        );

        final scheme = Theme.of(
          tester.element(find.byType(Scaffold)),
        ).colorScheme;
        expect(
          _effect(tester),
          ShimmerEffect(
            baseColor: scheme.surfaceContainerHighest,
            highlightColor: scheme.surface,
            duration: const Duration(milliseconds: 1500),
          ),
        );
        expect(tester.hasRunningAnimations, isTrue);
      },
    );

    testWidgets('stands still in the ${brightness.name} bone colour under '
        'reduce motion', (tester) async {
      await _pump(
        tester,
        const TwakeSkeleton(child: _row),
        still: true,
        brightness: brightness,
      );

      final scheme = Theme.of(
        tester.element(find.byType(Scaffold)),
      ).colorScheme;
      final effect = _effect(tester);
      expect(effect, isA<SolidColorEffect>());
      expect(
        (effect! as SolidColorEffect).color,
        scheme.surfaceContainerHighest,
      );
      expect(tester.hasRunningAnimations, isFalse);
    });
  }

  testWidgets('reads one label instead of the bones', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const TwakeSkeleton(
        semanticsLabel: 'Loading',
        child: Column(children: [Text('Fake name'), _row]),
      ),
    );

    expect(
      tester.getSemantics(find.byType(TwakeSkeleton)),
      matchesSemantics(label: 'Loading'),
    );
    expect(find.bySemanticsLabel('Fake name'), findsNothing);
    handle.dispose();
  });

  testWidgets('stops its ticker when removed', (tester) async {
    await _pump(tester, const TwakeSkeleton(child: _row));
    await _pump(tester, const SizedBox());

    expect(tester.hasRunningAnimations, isFalse);
  });
}
