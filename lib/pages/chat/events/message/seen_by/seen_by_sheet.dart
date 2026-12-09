import 'package:flutter/material.dart';
import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/seen_by/seen_by_sheet_style.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

typedef LoadSeenBy = Future<List<MessageReader>> Function();

class SeenBySheet extends StatefulWidget {
  const SeenBySheet({super.key, required this.loadReaders});

  final LoadSeenBy loadReaders;

  static Future<void> show(
    BuildContext context, {
    required LoadSeenBy loadReaders,
  }) => showAdaptiveBottomSheet<void>(
    context: context,
    builder: (context) => SeenBySheet(loadReaders: loadReaders),
  );

  @override
  State<SeenBySheet> createState() => _SeenBySheetState();
}

class _SeenBySheetState extends State<SeenBySheet> {
  late final Future<List<MessageReader>> _readers = widget.loadReaders();

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Scaffold(
      appBar: TwakeAppBar(
        title: l10n.seenBy,
        context: context,
        centerTitle: true,
        isDialog: true,
        leading: TwakeIconButton(
          icon: Icons.close_outlined,
          onTap: Navigator.of(context, rootNavigator: false).pop,
          tooltip: l10n.close,
        ),
      ),
      body: FutureBuilder<List<MessageReader>>(
        future: _readers,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(l10n.oopsSomethingWentWrong));
          }
          final readers = snapshot.data;
          if (readers == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (readers.isEmpty) {
            return Center(child: Text(l10n.nobodyHasSeenThisMessage));
          }
          return ListView.builder(
            itemCount: readers.length,
            itemBuilder: (context, index) =>
                _ReaderTile(reader: readers[index]),
          );
        },
      ),
    );
  }
}

class _ReaderTile extends StatelessWidget {
  const _ReaderTile({required this.reader});

  final MessageReader reader;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Avatar(mxContent: reader.avatarUri, name: reader.displayName),
      title: Text(reader.displayName),
      subtitle: Text(
        L10n.of(context)!.seenByLastSeen(reader.readAt.localizedTime(context)),
        style: SeenBySheetStyle.lastSeenTextStyle(context),
      ),
    );
  }
}
