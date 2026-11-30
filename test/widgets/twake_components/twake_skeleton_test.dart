import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton_style.dart';

const _row = Row(
  children: [
    TwakeSkeletonBone.circle(size: 48),
    SizedBox(width: 12),
    Expanded(child: TwakeSkeletonBone.line()),
    SizedBox(width: 12),
    TwakeSkeletonBone.rect(width: 40, height: 20, radius: 4),
  ],
);

Future<void> _pump(WidgetTester tester, Widget skeleton) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: skeleton),
      ),
    ),
  );
}

BoxDecoration _decorationOf(WidgetTester tester, Finder bone) =>
    tester
            .widget<Container>(
              find.descendant(of: bone, matching: find.byType(Container)),
            )
            .decoration!
        as BoxDecoration;

void main() {
  testWidgets('draws bones in the bone colour and their shapes', (
    tester,
  ) async {
    await _pump(tester, const TwakeSkeleton(child: _row));

    final circle = find.byType(TwakeSkeletonBone).at(0);
    expect(_decorationOf(tester, circle).shape, BoxShape.circle);
    expect(_decorationOf(tester, circle).color, TwakeSkeletonStyle.boneColor);
    expect(tester.getSize(circle), const Size.square(48));
    expect(
      _decorationOf(tester, find.byType(TwakeSkeletonBone).at(2)).borderRadius,
      BorderRadius.circular(4),
    );
  });

  testWidgets('a line fills its parent at the line height', (tester) async {
    await _pump(
      tester,
      const TwakeSkeleton(
        child: SizedBox(width: 200, child: TwakeSkeletonBone.line()),
      ),
    );

    expect(tester.getSize(find.byType(TwakeSkeletonBone)), const Size(200, 12));
    expect(
      _decorationOf(tester, find.byType(TwakeSkeletonBone)).borderRadius,
      BorderRadius.circular(6),
    );
  });

  testWidgets('sweeps a band across the bones', (tester) async {
    await _pump(tester, const TwakeSkeleton(child: _row));

    expect(find.byType(ShaderMask), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('stands still under reduce motion', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(body: TwakeSkeleton(child: _row)),
        ),
      ),
    );

    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reads one label instead of the bones', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const TwakeSkeleton(semanticsLabel: 'Loading', child: _row),
    );

    expect(
      tester.getSemantics(find.byType(TwakeSkeleton)),
      matchesSemantics(label: 'Loading'),
    );
    handle.dispose();
  });

  testWidgets('stops its ticker when removed', (tester) async {
    await _pump(tester, const TwakeSkeleton(child: _row));
    await _pump(tester, const SizedBox());

    expect(tester.hasRunningAnimations, isFalse);
  });
}
