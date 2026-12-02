part of 'personalize_drawings.dart';

/// A drawn [FloatingNavigationBar], the Chats tab selected, at the size of the
/// real one and scaled down to fit. With [search] a round search button ends
/// the bar; [animated] loops its opening into a field (the tabs fold away, a
/// close button comes), as the real one does when tapped.
class _MiniTabBar extends StatefulWidget {
  const _MiniTabBar({required this.search, required this.animated});

  final bool search;
  final bool animated;

  static const double _height = FloatingNavigationBar.height;
  static const double _gap = 8;

  /// The tabs of the real phone bar, at its minimum item width.
  static List<AdaptiveDestinationEnum> get _destinations =>
      AdaptiveDestinationEnum.barTabs;
  static double get _tabsWidth =>
      FloatingNavigationBar.minItemWidth * _destinations.length +
      2 * FloatingNavigationBar.innerPadding;
  static double get _width => _tabsWidth + _gap + _height;

  /// Closed, opening, open, closing: the loop of the demo.
  static final Animatable<double> _progress = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0), weight: 1000),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 400,
    ),
    TweenSequenceItem(tween: ConstantTween(1), weight: 1200),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 400,
    ),
  ]);

  @override
  State<_MiniTabBar> createState() => _MiniTabBarState();
}

class _MiniTabBarState extends State<_MiniTabBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final loop =
        widget.animated &&
        widget.search &&
        !MediaQuery.disableAnimationsOf(context);
    if (loop && !_controller.isAnimating) {
      unawaited(_controller.repeat());
    } else if (!loop) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void didUpdateWidget(_MiniTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    didChangeDependencies();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs(context);
    return MediaQuery.withNoTextScaling(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: _MiniTabBar._width,
          height: _MiniTabBar._height,
          child: widget.search
              ? AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) => _withSearch(
                    context,
                    tabs,
                    _MiniTabBar._progress.evaluate(_controller),
                  ),
                )
              : Center(child: tabs),
        ),
      ),
    );
  }

  Widget _tabs(BuildContext context) {
    final l10n = L10n.of(context)!;
    final colors = LinagoraSysColors.material();
    final labelStyle = LinagoraTextStyle.material().labelMedium;
    return FloatingCapsule(
      padding: const EdgeInsets.all(FloatingNavigationBar.innerPadding),
      child: SizedBox(
        width:
            FloatingNavigationBar.minItemWidth *
            _MiniTabBar._destinations.length,
        height: _MiniTabBar._height - 2 * FloatingNavigationBar.innerPadding,
        child: Row(
          children: [
            for (final destination in _MiniTabBar._destinations)
              _tab(destination, destination.label(l10n), colors, labelStyle),
          ],
        ),
      ),
    );
  }

  Widget _tab(
    AdaptiveDestinationEnum destination,
    String label,
    LinagoraSysColors colors,
    TextStyle labelStyle,
  ) {
    final selected = destination == AdaptiveDestinationEnum.rooms;
    return Container(
      width: FloatingNavigationBar.minItemWidth,
      decoration: selected
          ? ShapeDecoration(color: colors.surface, shape: const StadiumBorder())
          : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TwakeNavigationIcon(
            icon: _icon(destination),
            isSelected: selected,
            color: colors.onSurface,
          ),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: labelStyle.copyWith(
              color: selected ? colors.primary : colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  static IconData _icon(AdaptiveDestinationEnum destination) =>
      switch (destination) {
        AdaptiveDestinationEnum.contacts => Icons.people,
        AdaptiveDestinationEnum.rooms => Icons.chat_bubble,
        AdaptiveDestinationEnum.activity => Icons.notifications,
        AdaptiveDestinationEnum.settings => Icons.settings,
      };

  Widget _withSearch(BuildContext context, Widget tabs, double progress) {
    const height = _MiniTabBar._height;
    const gap = _MiniTabBar._gap;
    final tabsWidth = _MiniTabBar._tabsWidth;
    final fieldWidth = _MiniTabBar._width - gap - height;
    return Row(
      children: [
        if (progress < 1) ...[
          _reveal(tabsWidth * (1 - progress), tabsWidth, 1 - progress, tabs),
          SizedBox(width: gap * (1 - progress)),
        ],
        SizedBox(
          width: lerpDouble(height, fieldWidth, progress),
          height: height,
          child: FloatingCapsule(
            child: progress > 0.5
                ? _searchField(context, fieldWidth)
                : Icon(
                    Icons.search,
                    key: const ValueKey('personalize-mini-search-button'),
                    color: LinagoraSysColors.material().onSurface,
                  ),
          ),
        ),
        if (progress > 0) ...[
          SizedBox(width: gap * progress),
          _reveal(
            height * progress,
            height,
            progress,
            FloatingCapsule(
              child: SizedBox.square(
                dimension: height,
                child: Icon(
                  Icons.close,
                  color: LinagoraSysColors.material().onSurface,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _reveal(
    double width,
    double fullWidth,
    double opacity,
    Widget child,
  ) => SizedBox(
    width: width,
    height: _MiniTabBar._height,
    child: ClipRect(
      clipBehavior: width < fullWidth ? Clip.hardEdge : Clip.none,
      child: OverflowBox(
        alignment: AlignmentDirectional.centerStart,
        minWidth: fullWidth,
        maxWidth: fullWidth,
        child: Opacity(opacity: opacity.clamp(0, 1), child: child),
      ),
    ),
  );

  Widget _searchField(BuildContext context, double fieldWidth) {
    final colors = LinagoraSysColors.material();
    return OverflowBox(
      alignment: AlignmentDirectional.centerStart,
      minWidth: fieldWidth,
      maxWidth: fieldWidth,
      child: Row(
        key: const ValueKey('personalize-mini-search-field-bottom'),
        spacing: 8,
        children: [
          const SizedBox(width: 8),
          Icon(Icons.search, color: colors.onSurface),
          Text(
            L10n.of(context)!.search,
            style: LinagoraTextStyle.material().bodyLarge.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
