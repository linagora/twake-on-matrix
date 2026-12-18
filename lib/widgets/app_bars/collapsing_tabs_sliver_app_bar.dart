import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_ref_colors.dart';

class CollapsingTabsSliverAppBar extends StatelessWidget {
  const CollapsingTabsSliverAppBar({
    super.key,
    required this.header,
    required this.headerHeight,
    required this.tabTitles,
    required this.tabController,
    required this.innerBoxIsScrolled,
    required this.backgroundColor,
  });

  static const double _tabHeight = 46;

  final Widget header;
  final double headerHeight;
  final List<String> tabTitles;
  final TabController? tabController;
  final bool innerBoxIsScrolled;
  final Color backgroundColor;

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
    // The tabs grow with the text so that a long title wraps instead of being cut.
    final tabHeight = MediaQuery.textScalerOf(context).scale(_tabHeight);
    return TabBar(
      physics: const NeverScrollableScrollPhysics(),
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorColor: theme.colorScheme.primary,
      indicatorPadding: const EdgeInsets.symmetric(horizontal: 12.0),
      indicatorWeight: 3.0,
      labelStyle: titleStyle?.copyWith(color: theme.colorScheme.primary),
      unselectedLabelStyle: titleStyle?.copyWith(
        color: LinagoraRefColors.material().tertiary[30],
      ),
      tabs: tabTitles.map((title) {
        return Tab(
          height: tabHeight,
          child: Text(title, textAlign: TextAlign.center),
        );
      }).toList(),
      controller: tabController,
    );
  }
}
