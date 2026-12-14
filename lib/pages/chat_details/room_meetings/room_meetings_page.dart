import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/room_meetings_controller.dart';
import 'package:twake_chat/pages/meeting/widgets/meeting_content.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';

class RoomMeetingsPage extends ConsumerStatefulWidget {
  const RoomMeetingsPage({super.key, required this.roomId});

  final String roomId;

  static const shownCount = 3;

  @override
  ConsumerState<RoomMeetingsPage> createState() => _RoomMeetingsPageState();
}

class _RoomMeetingsPageState extends ConsumerState<RoomMeetingsPage> {
  static const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
  static const _gap = 12.0;

  bool _seeAll = false;

  @override
  Widget build(BuildContext context) {
    final meetings =
        ref.watch(roomMeetingsControllerProvider(widget.roomId)).value ??
        const <RoomMeeting>[];
    final baseUrl = ref.watch(
      loginHomeserverSummaryProvider.select(
        (summary) => summary?.videoCallBaseUrl,
      ),
    );
    final hasMore = meetings.length > RoomMeetingsPage.shownCount;
    final shown = _seeAll || !hasMore
        ? meetings
        : meetings.take(RoomMeetingsPage.shownCount).toList();

    return ListView(
      padding: _padding,
      children: [
        for (final item in shown) ...[
          _RoomMeetingRow(item: item, meetBaseUrl: baseUrl),
          const SizedBox(height: _gap),
        ],
        if (hasMore && !_seeAll)
          TextButton(
            onPressed: () => setState(() => _seeAll = true),
            child: Text(L10n.of(context)!.roomMeetingsSeeAll),
          ),
      ],
    );
  }
}

class _RoomMeetingRow extends StatelessWidget {
  const _RoomMeetingRow({required this.item, required this.meetBaseUrl});

  final RoomMeeting item;
  final String? meetBaseUrl;

  @override
  Widget build(BuildContext context) {
    final meeting = item.meeting;
    if (meeting == null) {
      return ListTile(
        leading: const Icon(Icons.event_busy_outlined),
        title: Text(L10n.of(context)!.roomMeetingDetailsUnavailable),
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: MeetingContent(meeting: meeting, meetBaseUrl: meetBaseUrl),
    );
  }
}
