import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/poll/widgets/poll_option_tile.dart';
import 'package:twake_chat/pages/poll/widgets/poll_style.dart';

class PollCard extends StatelessWidget {
  const PollCard({
    super.key,
    required this.poll,
    required this.textColor,
    required this.endOfBubbleWidget,
    required this.onChoose,
    required this.onTapEnded,
  });

  static const maxWidth = 320.0;
  static const _sectionGap = 12.0;
  static const _optionGap = 6.0;

  final Poll poll;
  final Color textColor;
  final Widget endOfBubbleWidget;
  final ValueChanged<String> onChoose;
  final VoidCallback onTapEnded;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final textStyle = LinagoraTextStyle.material();
    return ConstrainedBox(
      constraints: const BoxConstraints.tightFor(width: maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _PollHeader(
            question: poll.question,
            isEnded: poll.isEnded,
            textColor: textColor,
          ),
          for (final (index, option) in poll.options.indexed) ...[
            SizedBox(height: index == 0 ? _sectionGap : _optionGap),
            PollOptionTile(
              poll: poll,
              option: option,
              onChoose: onChoose,
              onTapEnded: onTapEnded,
            ),
          ],
          const SizedBox(height: _optionGap),
          if (poll.hasAllVotes && !poll.isEnded && !poll.canVote)
            Text(
              l10n.pollCannotVote,
              style: textStyle.bodySmall.copyWith(color: textColor),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  _summary(l10n),
                  style: textStyle.bodySmall.copyWith(color: textColor),
                ),
              ),
              endOfBubbleWidget,
            ],
          ),
        ],
      ),
    );
  }

  String _summary(L10n l10n) => [
    if (poll.showsResults && poll.isEnded) l10n.pollFinalResults,
    switch (poll.votesLoad) {
      PollVotesLoad.loading => l10n.pollVotesLoading,
      PollVotesLoad.incomplete => l10n.pollVotesIncomplete,
      PollVotesLoad.complete => _votes(l10n),
    },
    if (poll.allowsMultipleAnswers && !poll.isEnded) l10n.pollMultipleAnswers,
  ].join(' · ');

  String _votes(L10n l10n) => poll.showsResults
      ? l10n.pollVoteCount(poll.totalVotes)
      : l10n.pollResultsHidden;
}

class _PollHeader extends StatelessWidget {
  const _PollHeader({
    required this.question,
    required this.isEnded,
    required this.textColor,
  });

  static const _gap = 4.0;
  static const _iconSize = 14.0;

  final String question;
  final bool isEnded;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final textStyle = LinagoraTextStyle.material();
    final accent = PollStyle.of(context).ink.accent;
    final l10n = L10n.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(
              isEnded ? Icons.flag_rounded : Icons.bar_chart_rounded,
              size: _iconSize,
              color: accent,
            ),
            const SizedBox(width: _gap),
            Text(
              isEnded ? l10n.pollEnded : l10n.poll,
              style: textStyle.labelSmall.copyWith(color: accent),
            ),
          ],
        ),
        const SizedBox(height: _gap),
        Text(
          question,
          style: textStyle.titleSemibold.copyWith(color: textColor),
        ),
      ],
    );
  }
}
