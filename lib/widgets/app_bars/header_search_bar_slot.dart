import 'package:flutter/widgets.dart';

class HeaderSearchBarSlot extends StatelessWidget {
  const HeaderSearchBarSlot({super.key, required this.child});

  final Widget child;

  static const double fieldHeight = 40;
  static const double _topSpacing = 8;
  static const double _bottomSpacing = 8;
  static const double extent = _topSpacing + fieldHeight + _bottomSpacing;
  static const EdgeInsetsDirectional padding = EdgeInsetsDirectional.only(
    start: 16,
    end: 16,
    top: _topSpacing,
    bottom: _bottomSpacing,
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: SizedBox(height: fieldHeight, child: child),
    );
  }
}
