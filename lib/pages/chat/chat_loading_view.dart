import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_loading_view_style.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton_style.dart';

typedef _SkeletonMessage = ({bool own, double width, int lines});

/// The timeline while it loads, drawn as message bubbles from the bottom up.
class ChatLoadingView extends ConsumerWidget {
  /// A direct chat draws no avatar column or sender name, as its timeline.
  final bool isDirectChat;

  const ChatLoadingView({super.key, this.isDirectChat = false});

  // Newest first; a date separator closes each run of these.
  static const List<_SkeletonMessage> _messages = [
    (own: true, width: 0.45, lines: 1),
    (own: true, width: 0.75, lines: 2),
    (own: false, width: 0.6, lines: 1),
    (own: false, width: 0.4, lines: 1),
    (own: false, width: 0.85, lines: 3),
    (own: true, width: 0.35, lines: 1),
    (own: false, width: 0.7, lines: 2),
    (own: false, width: 0.5, lines: 1),
  ];

  static const int _itemsPerDay = 9;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alignOwnRight = ref.watch(alignOwnMessagesRightProvider);
    final showAvatars = !isDirectChat;
    return TwakeSkeleton(
      semanticsLabel: L10n.of(context)!.loading,
      child: ListView.builder(
        reverse: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        itemBuilder: (context, index) {
          final position = index % _itemsPerDay;
          if (position == _messages.length) return const _DateSkeleton();
          final message = _messages[position];
          final older = position + 1 < _messages.length
              ? _messages[position + 1]
              : null;
          final newer = position > 0 ? _messages[position - 1] : null;
          return _BubbleSkeleton(
            message: message,
            showsSenderName:
                showAvatars &&
                !message.own &&
                (older == null || older.own != message.own),
            alignEnd: message.own && alignOwnRight,
            avatar: showAvatars && !(message.own && alignOwnRight)
                ? newer == null || newer.own != message.own
                : null,
            gapAbove: older == null
                ? 0
                : older.own == message.own
                ? ChatLoadingViewStyle.sameSenderGap
                : ChatLoadingViewStyle.otherSenderGap,
          );
        },
      ),
    );
  }
}

class _BubbleSkeleton extends StatelessWidget {
  final _SkeletonMessage message;
  final bool alignEnd;
  final bool showsSenderName;

  /// Whether this bubble draws the avatar; null leaves no avatar column.
  final bool? avatar;
  final double gapAbove;

  const _BubbleSkeleton({
    required this.message,
    required this.alignEnd,
    required this.showsSenderName,
    required this.avatar,
    required this.gapAbove,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = this.avatar;
    final maxWidth = MessageStyle.messageBubbleWidth(context);
    return Padding(
      padding:
          (alignEnd
                  ? ChatLoadingViewStyle.ownPadding
                  : ChatLoadingViewStyle.receivedPadding)
              .add(EdgeInsets.only(top: gapAbove)),
      child: Row(
        mainAxisAlignment: alignEnd
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (avatar != null) ...[
            avatar
                ? const Bone.circle(size: ChatLoadingViewStyle.avatarSize)
                : const SizedBox(width: ChatLoadingViewStyle.avatarSize),
            const SizedBox(width: ChatLoadingViewStyle.avatarGap),
          ],
          Flexible(
            child: Bone(
              width: maxWidth * message.width,
              height:
                  ChatLoadingViewStyle.oneLineBubbleHeight +
                  (message.lines - 1) * ChatLoadingViewStyle.lineHeight +
                  (showsSenderName ? ChatLoadingViewStyle.senderNameHeight : 0),
              borderRadius: BubbleRadius.all,
            ),
          ),
        ],
      ),
    );
  }
}

class _DateSkeleton extends StatelessWidget {
  const _DateSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: ChatLoadingViewStyle.datePadding,
      child: Center(
        child: Bone(
          width: ChatLoadingViewStyle.dateWidth,
          height: ChatLoadingViewStyle.dateHeight,
          uniRadius: TwakeSkeletonStyle.radius,
        ),
      ),
    );
  }
}
