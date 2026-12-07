import 'package:flutter/material.dart';

class CollapsingTabsSliverAppBar extends StatelessWidget {
  const CollapsingTabsSliverAppBar({
    super.key,
    required this.header,
    required this.headerHeight,
    required this.tabTitles,
    required this.tabController,
    required this.innerBoxIsScrolled,
    required this.backgroundColor,
    required this.unselectedTabColor,
    this.tabOverlayColor,
  });

  final Widget header;
  final double headerHeight;
  final List<String> tabTitles;
  final TabController? tabController;
  final bool innerBoxIsScrolled;
  final Color backgroundColor;
  final Color? unselectedTabColor;
  final WidgetStateProperty<Color?>? tabOverlayColor;

  @override
  Widget build(BuildContext context) {
    final tabBar = _buildTabBar(context);
    return SliverAppBar(
      backgroundColor: backgroundColor,
      toolbarHeight: 0,
      expandedHeight: headerHeight + tabBar.preferredSize.height,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: header,
        ),
      ),
      automaticallyImplyLeading: false,
      pinned: true,
      forceElevated: innerBoxIsScrolled,
      bottom: tabBar,
    );
  }

  TabBar _buildTabBar(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleSmall;
    return TabBar(
      physics: const NeverScrollableScrollPhysics(),
      overlayColor: tabOverlayColor,
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorColor: theme.colorScheme.primary,
      indicatorPadding: const EdgeInsets.symmetric(horizontal: 12.0),
      indicatorWeight: 3.0,
      labelStyle: titleStyle?.copyWith(color: theme.colorScheme.primary),
      unselectedLabelStyle: titleStyle?.copyWith(color: unselectedTabColor),
      tabs: tabTitles.map((title) {
        return Tab(
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.fade,
          ),
        );
      }).toList(),
      controller: tabController,
    );
  }
}
