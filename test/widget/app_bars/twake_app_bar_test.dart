import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_action.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

import '../../utils/app_theme.dart';

TwakeUiColors _tokens(Brightness b) =>
    b == Brightness.dark ? TwakeUiColors.dark : TwakeUiColors.light;

const _phone = Size(400, 800);
const _wide = Size(1400, 900);

/// What a test asks of the bar, beside the size of the screen.
class _Bar {
  const _Bar({
    this.withDivider = false,
    this.isDialog = false,
    this.backgroundColor,
    this.capsuleActions = const [],
    this.titleTrailing,
  });

  final bool withDivider;
  final bool isDialog;
  final Color? backgroundColor;
  final List<Widget> capsuleActions;
  final Widget? titleTrailing;
}

Future<void> _pump(
  WidgetTester tester,
  Size size, [
  _Bar bar = const _Bar(),
  Brightness brightness = Brightness.light,
]) async {
  final theme = await appThemeOf(tester, brightness);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Builder(
        builder: (context) => Theme(
          data: theme,
          child: Builder(
            builder: (context) => Scaffold(
              appBar: TwakeAppBar(
                title: 'Settings',
                context: context,
                withDivider: bar.withDivider,
                isDialog: bar.isDialog,
                backgroundColor: bar.backgroundColor,
                capsuleActions: bar.capsuleActions,
                titleTrailing: bar.titleTrailing,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The colour the icon of the capsule is drawn in, under the app theme.
Color? _iconColor(WidgetTester tester) =>
    IconTheme.of(tester.element(find.byIcon(Icons.done_all))).color;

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
  _phoneBarTests();
  _phoneTitleTests();
  _phoneCapsuleTests();
  _wideBarTests();
  _actionTests();
}

void _phoneBarTests() {
  group('TwakeAppBar on a phone', () {
    for (final brightness in Brightness.values) {
      testWidgets(
        'is the paper colour of the theme and 56 pt high, whatever colour it '
        'is given (${brightness.name})',
        (tester) async {
          await _pump(
            tester,
            _phone,
            const _Bar(backgroundColor: Colors.red),
            brightness,
          );

          final surface = tester.widget<Material>(
            find.descendant(
              of: find.byType(AppBar),
              matching: find.byType(Material),
            ),
          );
          expect(surface.color, _tokens(brightness).background.paper);
          expect(tester.getSize(find.byType(AppBar)).height, 56);
        },
      );
    }

    testWidgets('draws no divider, even when asked for one', (tester) async {
      await _pump(tester, _phone, const _Bar(withDivider: true));

      expect(tester.widget<AppBar>(find.byType(AppBar)).bottom, isNull);
    });
  });
}

void _phoneTitleTests() {
  group('TwakeAppBar title on a phone', () {
    testWidgets('is a centred 17 pt semi-bold, also in dialog mode', (
      tester,
    ) async {
      await _pump(tester, _phone, const _Bar(isDialog: true));

      final style = tester.widget<Text>(find.text('Settings')).style!;
      expect(style.fontSize, 17);
      expect(style.fontWeight, FontWeight.w600);
      expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, isTrue);
    });

    testWidgets('stays so under a theme without the text extension', (
      tester,
    ) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              appBar: TwakeAppBar(
                title: 'Settings',
                context: context,
                isDialog: true,
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(find.text('Settings')).style!.fontSize, 17);
    });

    testWidgets('shows what follows the title next to it', (tester) async {
      await _pump(tester, _phone, const _Bar(titleTrailing: Text('3')));

      final title = tester.getRect(find.text('Settings'));
      final count = tester.getRect(find.text('3'));
      expect(count.left, title.right + 8);
      expect(count.center.dy, closeTo(title.center.dy, 1));
    });
  });
}

void _phoneCapsuleTests() {
  group('TwakeAppBar capsule actions on a phone', () {
    testWidgets('float outside the bar, centred on it, '
        '16 pt from the edge', (tester) async {
      await _pump(tester, _phone, _Bar(capsuleActions: [_action()]));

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

    testWidgets('keep 8 pt between them', (tester) async {
      await _pump(
        tester,
        _phone,
        _Bar(
          capsuleActions: [
            _action(),
            TwakeAppBarAction(
              key: const Key('second'),
              icon: Icons.search,
              tooltip: 'Search',
              onPressed: () {},
            ),
          ],
        ),
      );

      expect(
        tester.getRect(find.byKey(const Key('second'))).left -
            tester.getRect(find.byKey(const Key('action'))).right,
        8,
      );
    });
  });
}

void _wideBarTests() {
  group('TwakeAppBar on a wide screen', () {
    testWidgets('keeps its divider and draws no capsule action', (
      tester,
    ) async {
      await _pump(
        tester,
        _wide,
        _Bar(withDivider: true, capsuleActions: [_action()]),
      );

      expect(tester.widget<AppBar>(find.byType(AppBar)).bottom, isNotNull);
      expect(find.byKey(const Key('action')), findsNothing);
    });
  });
}

void _actionTests() {
  group('TwakeAppBarAction', () {
    for (final brightness in Brightness.values) {
      testWidgets('is a floating capsule with a primary-text 18 pt icon '
          '(${brightness.name})', (tester) async {
        await _pump(
          tester,
          _phone,
          _Bar(capsuleActions: [_action()]),
          brightness,
        );

        expect(find.byType(FloatingCapsule), findsOneWidget);
        final icon = tester.widget<IconButton>(find.byType(IconButton));
        expect(icon.iconSize, 18);
        expect(icon.color, _tokens(brightness).text.primary);
      });
    }

    testWidgets('names its action for screen readers', (tester) async {
      await _pump(tester, _phone, _Bar(capsuleActions: [_action()]));

      expect(find.byTooltip('Mark all read'), findsOneWidget);
    });

    testWidgets('runs its action on a tap', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        _phone,
        _Bar(capsuleActions: [_action(onPressed: () => taps++)]),
      );

      await tester.tap(find.byKey(const Key('action')));

      expect(taps, 1);
    });

    for (final brightness in Brightness.values) {
      testWidgets('without an action is disabled and greyed out '
          '(${brightness.name})', (tester) async {
        await _pump(
          tester,
          _phone,
          _Bar(capsuleActions: [_action()]),
          brightness,
        );

        expect(
          tester.widget<IconButton>(find.byType(IconButton)).onPressed,
          isNull,
        );
        expect(
          _iconColor(tester),
          _tokens(brightness).text.primary.withValues(
            alpha: LinagoraStateLayer.disabledContentOpacity,
          ),
        );
      });

      testWidgets('with an action draws its icon in the primary text colour '
          '(${brightness.name})', (tester) async {
        await _pump(
          tester,
          _phone,
          _Bar(capsuleActions: [_action(onPressed: () {})]),
          brightness,
        );

        expect(_iconColor(tester), _tokens(brightness).text.primary);
      });
    }
  });
}
