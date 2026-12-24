import 'package:flutter/material.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/edit_history/edit_history_sheet_style.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

typedef LoadEditHistory = Future<List<MessageVersion>> Function();

class EditHistorySheet extends StatefulWidget {
  const EditHistorySheet({super.key, required this.loadVersions});

  final LoadEditHistory loadVersions;

  static Future<void> show(
    BuildContext context, {
    required LoadEditHistory loadVersions,
  }) => showAdaptiveBottomSheet<void>(
    context: context,
    builder: (context) => EditHistorySheet(loadVersions: loadVersions),
  );

  @override
  State<EditHistorySheet> createState() => _EditHistorySheetState();
}

class _EditHistorySheetState extends State<EditHistorySheet> {
  late final Future<List<MessageVersion>> _versions = widget.loadVersions();

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Scaffold(
      appBar: TwakeAppBar(
        title: l10n.editHistory,
        context: context,
        centerTitle: true,
        isDialog: true,
        leading: TwakeIconButton(
          icon: Icons.close_outlined,
          onTap: Navigator.of(context, rootNavigator: false).pop,
          tooltip: l10n.close,
        ),
      ),
      body: FutureBuilder<List<MessageVersion>>(
        future: _versions,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(l10n.oopsSomethingWentWrong));
          }
          final versions = snapshot.data;
          if (versions == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView.builder(
            itemCount: versions.length,
            itemBuilder: (context, index) =>
                _VersionTile(version: versions[index], isCurrent: index == 0),
          );
        },
      ),
    );
  }
}

class _VersionTile extends StatelessWidget {
  const _VersionTile({required this.version, required this.isCurrent});

  final MessageVersion version;

  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final time = version.sentAt.localizedTime(context);
    return ListTile(
      title: Text(
        version.body,
        style: EditHistorySheetStyle.bodyTextStyle(context),
      ),
      subtitle: Text(
        isCurrent
            ? '$time · ${L10n.of(context)!.editHistoryCurrentVersion}'
            : time,
        style: EditHistorySheetStyle.timeTextStyle(context),
      ),
    );
  }
}
