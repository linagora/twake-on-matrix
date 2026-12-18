import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton_style.dart';

const _row = Row(
  children: [
    Bone.circle(size: 48),
    SizedBox(width: 12),
    Expanded(child: Bone(height: 12)),
  ],
);

Future<void> _pump(WidgetTester tester, Widget skeleton, {bool still = false}) {
  return tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: MaterialApp(
        home: Scaffold(
          body: Padding(padding: const EdgeInsets.all(16), child: skeleton),
        ),
      ),
    ),
  );
}

PaintingEffect? _effect(WidgetTester tester) => tester
    .widget<Skeletonizer>(find.byWidgetPredicate((w) => w is Skeletonizer))
    .effect;

void main() {
  testWidgets('sweeps our bone colours every 1.5 s', (tester) async {
    await _pump(tester, const TwakeSkeleton(child: _row));

    expect(
      _effect(tester),
      const ShimmerEffect(
        baseColor: TwakeSkeletonStyle.boneColor,
        highlightColor: TwakeSkeletonStyle.highlightColor,
        duration: Duration(milliseconds: 1500),
      ),
    );
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('stands still in the bone colour under reduce motion', (
    tester,
  ) async {
    await _pump(tester, const TwakeSkeleton(child: _row), still: true);

    final effect = _effect(tester);
    expect(effect, isA<SolidColorEffect>());
    expect((effect! as SolidColorEffect).color, TwakeSkeletonStyle.boneColor);
    expect(tester.hasRunningAnimations, isFalse);
  });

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
