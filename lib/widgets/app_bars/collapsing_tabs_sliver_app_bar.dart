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

  static const double _maxHeaderTextScaleFactor = 1.34;
  static const int _maxFixedTabs = 4;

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
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: _maxHeaderTextScaleFactor,
            child: header,
          ),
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
    final isScrollable = tabTitles.length > _maxFixedTabs;
    return TabBar(
      isScrollable: isScrollable,
      tabAlignment: isScrollable ? TabAlignment.start : null,
      physics: isScrollable ? null : const NeverScrollableScrollPhysics(),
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
