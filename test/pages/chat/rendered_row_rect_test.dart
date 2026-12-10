import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/chat.dart';

class _KeptAlive extends StatefulWidget {
  const _KeptAlive({super.key});

  @override
  State<_KeptAlive> createState() => _KeptAliveState();
}

class _KeptAliveState extends State<_KeptAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return const SizedBox(height: 75);
  }
}

void main() {
  const viewportHeight = 600.0;
  const targetKey = ValueKey('target');

  Widget list(ScrollController controller) => MaterialApp(
    home: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: viewportHeight,
        child: ListView.builder(
          controller: controller,
          itemCount: 200,
          itemBuilder: (_, i) => _KeptAlive(key: i == 2 ? targetKey : null),
        ),
      ),
    ),
  );

  testWidgets('gives where a row on screen sits in the viewport', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(list(controller));

    final rect = renderedRowRect(
      controller,
      tester.element(find.byKey(targetKey)),
    );

    expect(rect, const Rect.fromLTWH(0, 150, 800, 75));
  });

  testWidgets('is null for a row kept alive off screen', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(list(controller));
    controller.jumpTo(5000);
    await tester.pump();

    final row = find.byKey(targetKey, skipOffstage: false);
    expect(tester.renderObject<RenderBox>(row).hasSize, isTrue);

    expect(renderedRowRect(controller, tester.element(row)), isNull);
  });

  testWidgets('is null without a row', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(list(controller));

    expect(renderedRowRect(controller, null), isNull);
  });
}
