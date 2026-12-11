import 'package:twake_chat/domain/model/app_grid/linagora_applications.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_item.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_overlay_style.dart';
import 'package:flutter/material.dart';

class AppGridDashboardOverlay extends StatelessWidget {
  final LinagoraApplications _linagoraApplications;

  const AppGridDashboardOverlay(this._linagoraApplications, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppGridDashboardOverlayStyle.widthAppGrid(_linagoraApplications),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        boxShadow: AppGridDashboardOverlayStyle.boxShadow,
        borderRadius: BorderRadius.circular(
          AppGridDashboardOverlayStyle.borderRadius,
        ),
      ),
      padding: AppGridDashboardOverlayStyle.padding,
      child: Wrap(
        children: _linagoraApplications.apps
            .map((app) => AppGridDashboardItem(app))
            .toList(),
      ),
    );
  }
}
