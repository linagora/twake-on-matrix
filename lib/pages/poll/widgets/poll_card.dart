import 'package:flutter/material.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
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
  });

  static const maxWidth = 320.0;
  static const _sectionGap = 12.0;
  static const _optionGap = 6.0;

  final Poll poll;
  final Color textColor;
  final Widget endOfBubbleWidget;
  final ValueChanged<String> onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints.tightFor(width: maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _PollHeader(question: poll.question, textColor: textColor),
          for (final (index, option) in poll.options.indexed) ...[
            SizedBox(height: index == 0 ? _sectionGap : _optionGap),
            PollOptionTile(poll: poll, option: option, onChoose: onChoose),
          ],
          const SizedBox(height: _optionGap),
          if (!poll.isEnded && !poll.canVote)
            Text(
              l10n.pollCannotVote,
              style: textTheme.bodySmall?.copyWith(color: textColor),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  _summary(l10n),
                  style: textTheme.bodySmall?.copyWith(color: textColor),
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
    if (poll.isEnded) l10n.pollEnded,
    poll.showsResults
        ? l10n.pollVoteCount(poll.totalVotes)
        : l10n.pollResultsHidden,
    if (poll.allowsMultipleAnswers && !poll.isEnded) l10n.pollMultipleAnswers,
  ].join(' · ');
}

class _PollHeader extends StatelessWidget {
  const _PollHeader({required this.question, required this.textColor});

  static const _gap = 4.0;
  static const _iconSize = 14.0;

  final String question;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = PollStyle.of(context).ink.accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.bar_chart_rounded, size: _iconSize, color: accent),
            const SizedBox(width: _gap),
            Text(
              L10n.of(context)!.poll,
              style: textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: _gap),
        Text(
          question,
          style: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        ),
      ],
    );
  }
}
