import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/pages/chat_list/chat_list_skeletonizer_style.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton_style.dart';

/// The chat list while the first sync runs, drawn as its rows.
class ChatListSkeleton extends StatelessWidget {
  const ChatListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return TwakeSkeleton(
      semanticsLabel: L10n.of(context)!.loading,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView.builder(
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _rowCount(constraints.maxHeight),
          itemBuilder: (context, index) => _ChatListSkeletonRow(index: index),
        ),
      ),
    );
  }

  static int _rowCount(double height) => height.isFinite
      ? (height / ChatListItemStyle.chatItemHeight).ceil()
      : ChatListSkeletonizerStyle.itemCount;
}

class _ChatListSkeletonRow extends StatelessWidget {
  final int index;

  const _ChatListSkeletonRow({required this.index});

  @override
  Widget build(BuildContext context) {
    const widths = ChatListSkeletonizerStyle.titleWidthFactors;
    return Container(
      height: ChatListItemStyle.chatItemHeight,
      padding: ChatListItemStyle.paddingBody,
      child: Row(
        children: [
          const Padding(
            padding: ChatListItemStyle.paddingAvatar,
            child: Bone.circle(size: AvatarStyle.defaultSize),
          ),
          Expanded(
            child: Padding(
              padding: ChatListItemStyle.padding,
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Bone(
                          width:
                              constraints.maxWidth *
                              widths[index % widths.length],
                          height: ChatListSkeletonizerStyle.titleHeight,
                          uniRadius: TwakeSkeletonStyle.radius,
                        ),
                        const Spacer(),
                        const Bone(
                          width: ChatListSkeletonizerStyle.timeWidth,
                          height: ChatListSkeletonizerStyle.timeHeight,
                          uniRadius: TwakeSkeletonStyle.radius,
                        ),
                      ],
                    ),
                    const SizedBox(height: ChatListSkeletonizerStyle.lineGap),
                    Bone(
                      width:
                          constraints.maxWidth *
                          (widths[(index + 3) % widths.length] +
                              ChatListSkeletonizerStyle.previewExtraFactor),
                      height: TwakeSkeletonStyle.lineHeight,
                      uniRadius: TwakeSkeletonStyle.radius,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
