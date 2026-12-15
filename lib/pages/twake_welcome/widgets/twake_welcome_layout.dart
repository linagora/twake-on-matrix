import 'dart:math' as math;

import 'package:flutter/material.dart';

enum _Slot { header, actions }

/// [actions] at the bottom and [header] in the middle of the screen. On a
/// short window the header moves up, then shrinks, instead of going under the
/// actions.
class TwakeWelcomeLayout extends StatelessWidget {
  const TwakeWelcomeLayout({
    super.key,
    required this.header,
    required this.actions,
  });

  final Widget header;
  final Widget actions;

  static const double minGap = 24;

  @override
  Widget build(BuildContext context) {
    return CustomMultiChildLayout(
      delegate: _WelcomeLayoutDelegate(
        // Holds the status bar and the app bar the body extends behind.
        topInset: MediaQuery.paddingOf(context).top,
      ),
      children: [
        LayoutId(
          id: _Slot.header,
          child: LayoutBuilder(
            builder: (context, constraints) => FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: header,
              ),
            ),
          ),
        ),
        LayoutId(id: _Slot.actions, child: actions),
      ],
    );
  }
}

class _WelcomeLayoutDelegate extends MultiChildLayoutDelegate {
  _WelcomeLayoutDelegate({required this.topInset});

  final double topInset;

  @override
  void performLayout(Size size) {
    final actions = layoutChild(_Slot.actions, BoxConstraints.loose(size));
    final actionsTop = size.height - actions.height;
    positionChild(
      _Slot.actions,
      Offset((size.width - actions.width) / 2, actionsTop),
    );

    final bottom = actionsTop - TwakeWelcomeLayout.minGap;
    final header = layoutChild(
      _Slot.header,
      BoxConstraints.loose(Size(size.width, math.max(0, bottom - topInset))),
    );
    final centered = (size.height - header.height) / 2;
    positionChild(
      _Slot.header,
      Offset(
        (size.width - header.width) / 2,
        math.min(centered, bottom - header.height),
      ),
    );
  }

  @override
  bool shouldRelayout(_WelcomeLayoutDelegate oldDelegate) =>
      oldDelegate.topInset != topInset;
}
