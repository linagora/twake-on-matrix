import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_action.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

const _phone = Size(400, 800);
const _wide = Size(1400, 900);

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  bool withDivider = false,
  bool isDialog = false,
  Color? backgroundColor,
  List<Widget> capsuleActions = const [],
  Widget? titleTrailing,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Theme(
          data: TwakeThemes.buildTheme(context, Brightness.light),
          child: Builder(
            builder: (context) => Scaffold(
              appBar: TwakeAppBar(
                title: 'Settings',
                context: context,
                withDivider: withDivider,
                isDialog: isDialog,
                backgroundColor: backgroundColor,
                capsuleActions: capsuleActions,
                titleTrailing: titleTrailing,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

TwakeAppBarAction _action({VoidCallback? onPressed}) => TwakeAppBarAction(
  key: const Key('action'),
  icon: Icons.done_all,
  tooltip: 'Mark all read',
  onPressed: onPressed,
);

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  group('TwakeAppBar on a phone', () {
    testWidgets('is white and 56 pt high, whatever colour it is given', (
      tester,
    ) async {
      await _pump(tester, size: _phone, backgroundColor: Colors.red);

      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.backgroundColor, LinagoraSysColors.material().onPrimary);
      expect(tester.getSize(find.byType(AppBar)).height, 56);
    });

    testWidgets('draws no divider, even when asked for one', (tester) async {
      await _pump(tester, size: _phone, withDivider: true);

      expect(tester.widget<AppBar>(find.byType(AppBar)).bottom, isNull);
    });

    testWidgets('centres a 17 pt semi-bold title, also in dialog mode', (
      tester,
    ) async {
      await _pump(tester, size: _phone, isDialog: true);

      final style = tester.widget<Text>(find.text('Settings')).style!;
      expect(style.fontSize, 17);
      expect(style.fontWeight, FontWeight.w600);
      expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, isTrue);
    });

    testWidgets('shows what follows the title next to it', (tester) async {
      await _pump(tester, size: _phone, titleTrailing: const Text('3'));

      final title = tester.getRect(find.text('Settings'));
      final count = tester.getRect(find.text('3'));
      expect(count.left, title.right + 8);
      expect(count.center.dy, closeTo(title.center.dy, 1));
    });

    testWidgets('floats its capsule actions outside the bar, centred on it, '
        '16 pt from the edge', (tester) async {
      await _pump(tester, size: _phone, capsuleActions: [_action()]);

      final capsule = find.byKey(const Key('action'));
      expect(
        find.ancestor(of: capsule, matching: find.byType(AppBar)),
        findsNothing,
      );
      final rect = tester.getRect(capsule);
      final bar = tester.getRect(find.byType(AppBar));
      expect(rect.size, const Size(40, 40));
      expect(rect.right, _phone.width - 16);
      expect(rect.center.dy, bar.center.dy);
    });

    testWidgets('keeps 8 pt between two capsule actions', (tester) async {
      await _pump(
        tester,
        size: _phone,
        capsuleActions: [
          _action(),
          TwakeAppBarAction(
            key: const Key('second'),
            icon: Icons.search,
            tooltip: 'Search',
            onPressed: () {},
          ),
        ],
      );

      expect(
        tester.getRect(find.byKey(const Key('second'))).left -
            tester.getRect(find.byKey(const Key('action'))).right,
        8,
      );
    });
  });

  group('TwakeAppBar on a wide screen', () {
    testWidgets('keeps its divider and puts its capsule actions in the bar', (
      tester,
    ) async {
      await _pump(
        tester,
        size: _wide,
        withDivider: true,
        capsuleActions: [_action()],
      );

      expect(tester.widget<AppBar>(find.byType(AppBar)).bottom, isNotNull);
      expect(
        find.ancestor(
          of: find.byKey(const Key('action')),
          matching: find.byType(AppBar),
        ),
        findsOneWidget,
      );
    });
  });

  group('TwakeAppBarAction', () {
    testWidgets('on a phone is a floating capsule with a dark 18 pt icon', (
      tester,
    ) async {
      await _pump(tester, size: _phone, capsuleActions: [_action()]);

      expect(find.byType(FloatingCapsule), findsOneWidget);
      final icon = tester.widget<IconButton>(find.byType(IconButton));
      expect(icon.iconSize, 18);
      expect(icon.color, LinagoraSysColors.material().onSurface);
    });

    testWidgets('on a wide screen is a bare icon', (tester) async {
      await _pump(tester, size: _wide, capsuleActions: [_action()]);

      expect(find.byType(FloatingCapsule), findsNothing);
      expect(find.byIcon(Icons.done_all), findsOneWidget);
    });

    testWidgets('names its action for screen readers', (tester) async {
      await _pump(tester, size: _phone, capsuleActions: [_action()]);

      expect(find.byTooltip('Mark all read'), findsOneWidget);
    });

    testWidgets('runs its action on a tap', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        size: _phone,
        capsuleActions: [_action(onPressed: () => taps++)],
      );

      await tester.tap(find.byKey(const Key('action')));

      expect(taps, 1);
    });

    testWidgets('without an action is disabled', (tester) async {
      await _pump(tester, size: _phone, capsuleActions: [_action()]);

      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
    });
  });
}
