import 'dart:math';

import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_ref_colors.dart';
import 'package:twake_chat/utils/largest_text_size.dart';
import 'package:twake_chat/widgets/measure_size.dart';

class CollapsingTabsSliverAppBar extends StatefulWidget {
  const CollapsingTabsSliverAppBar({
    super.key,
    required this.header,
    required this.headerHeight,
    required this.tabTitles,
    required this.tabController,
    required this.innerBoxIsScrolled,
    required this.backgroundColor,
  });

  final Widget header;

  final double headerHeight;
  final List<String> tabTitles;
  final TabController? tabController;
  final bool innerBoxIsScrolled;
  final Color backgroundColor;

  static const double _tabHeight = 46;
  static const double _tabVerticalPadding = 24;

  static double _tabHeightFor(Size title) =>
      max(_tabHeight, title.height + _tabVerticalPadding);

  static Size _largestTitle(BuildContext context, List<String> titles) =>
      largestTextSize(context, titles, Theme.of(context).textTheme.titleSmall);

  static double tabBarGrowth(BuildContext context, List<String> titles) =>
      _tabHeightFor(_largestTitle(context, titles)) - _tabHeight;

  @override
  State<CollapsingTabsSliverAppBar> createState() =>
      _CollapsingTabsSliverAppBarState();
}

class _CollapsingTabsSliverAppBarState
    extends State<CollapsingTabsSliverAppBar> {
  static const double _indicatorWeight = 3;
  static const double _fittedLabelPadding = 4;

  double _contentHeight = 0;

  @override
  Widget build(BuildContext context) {
    final tabBar = _buildTabBar(context);
    return SliverAppBar(
      backgroundColor: widget.backgroundColor,
      toolbarHeight: 0,
      expandedHeight:
          max(widget.headerHeight, _contentHeight) +
          tabBar.preferredSize.height,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: MeasureSize(
            onChange: (size) => setState(() => _contentHeight = size.height),
            child: widget.header,
          ),
        ),
      ),
      automaticallyImplyLeading: false,
      pinned: true,
      forceElevated: widget.innerBoxIsScrolled,
      bottom: tabBar,
    );
  }

  PreferredSizeWidget _buildTabBar(BuildContext context) {
    final titles = CollapsingTabsSliverAppBar._largestTitle(
      context,
      widget.tabTitles,
    );
    final tabHeight = CollapsingTabsSliverAppBar._tabHeightFor(titles);
    final fittedWidth = titles.width + 2 * _fittedLabelPadding;
    return PreferredSize(
      preferredSize: Size.fromHeight(tabHeight + _indicatorWeight),
      child: LayoutBuilder(
        builder: (context, constraints) => _tabBar(
          context,
          tabHeight: tabHeight,
          fits: fittedWidth <= constraints.maxWidth / widget.tabTitles.length,
        ),
      ),
    );
  }

  Widget _tabBar(
    BuildContext context, {
    required double tabHeight,
    required bool fits,
  }) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleSmall;
    return TabBar(
      isScrollable: !fits,
      tabAlignment: fits ? TabAlignment.fill : TabAlignment.start,
      labelPadding: fits
          ? const EdgeInsets.symmetric(horizontal: _fittedLabelPadding)
          : null,
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorColor: theme.colorScheme.primary,
      indicatorPadding: const EdgeInsets.symmetric(horizontal: 12.0),
      indicatorWeight: _indicatorWeight,
      labelStyle: titleStyle?.copyWith(color: theme.colorScheme.primary),
      unselectedLabelStyle: titleStyle?.copyWith(
        color: LinagoraRefColors.material().tertiary[30],
      ),
      tabs: widget.tabTitles.map((title) {
        return Tab(
          height: tabHeight,
          child: Text(title, maxLines: 1, softWrap: false),
        );
      }).toList(),
      controller: widget.tabController,
    );
  }
}
