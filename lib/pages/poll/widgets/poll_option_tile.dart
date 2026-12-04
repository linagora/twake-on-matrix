import 'package:flutter/material.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_option_result.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/poll/widgets/poll_style.dart';

class PollOptionTile extends StatelessWidget {
  const PollOptionTile({
    super.key,
    required this.poll,
    required this.option,
    required this.onChoose,
  });

  final Poll poll;
  final PollOptionResult option;
  final ValueChanged<String> onChoose;

  bool get _isChosen => poll.ownOptionIds.contains(option.id);

  VoidCallback? get _onTap => poll.canVote ? () => onChoose(option.id) : null;

  String _semanticsValue(L10n l10n) {
    final place = l10n.pollOptionPosition(
      poll.options.indexOf(option) + 1,
      poll.options.length,
    );
    if (!poll.showsResults) return place;
    return '${l10n.pollVoteCount(option.votes)}, $place';
  }

  @override
  Widget build(BuildContext context) {
    final multiple = poll.allowsMultipleAnswers;
    return Semantics(
      container: true,
      button: true,
      enabled: poll.canVote,
      label: option.text,
      value: _semanticsValue(L10n.of(context)!),
      selected: multiple ? null : _isChosen,
      checked: multiple ? _isChosen : null,
      onTap: _onTap,
      child: ExcludeSemantics(
        child: _OptionSurface(
          tapKey: ValueKey('poll_option_${option.id}'),
          isChosen: _isChosen,
          onTap: _onTap,
          child: _OptionRow(poll: poll, option: option, isChosen: _isChosen),
        ),
      ),
    );
  }
}

class _OptionSurface extends StatelessWidget {
  const _OptionSurface({
    required this.tapKey,
    required this.isChosen,
    required this.onTap,
    required this.child,
  });

  final Key tapKey;
  final bool isChosen;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = PollStyle.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: isChosen ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : PollStyle.colorDuration,
      curve: PollStyle.colorCurve,
      child: child,
      builder: (context, chosenAmount, child) {
        final colors = style.rowColors(chosenAmount);
        final shape = RoundedRectangleBorder(
          borderRadius: PollStyle.rowRadius,
          side: BorderSide(
            color: colors.border,
            width: PollStyle.rowBorderWidth,
          ),
        );
        return Material(
          color: colors.background,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: tapKey,
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: PollStyle.rowMinHeight,
              ),
              child: Padding(padding: PollStyle.rowPadding, child: child),
            ),
          ),
        );
      },
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.poll,
    required this.option,
    required this.isChosen,
  });

  final Poll poll;
  final PollOptionResult option;
  final bool isChosen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ink = PollStyle.of(context).ink;
    return Row(
      children: [
        _Marker(isChosen: isChosen, isSquare: poll.allowsMultipleAnswers),
        const SizedBox(width: PollStyle.rowGap),
        Expanded(
          child: Text(
            option.text,
            style: textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w500,
              color: ink.label,
            ),
          ),
        ),
        if (poll.showsResults) ...[
          const SizedBox(width: PollStyle.rowGap),
          Text(
            '${option.votes}',
            style: textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: ink.accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker({required this.isChosen, required this.isSquare});

  static const _squareRadius = BorderRadius.all(Radius.circular(6));
  static const _ringWidth = 1.6;
  static const _checkSize = 16.0;

  final bool isChosen;
  final bool isSquare;

  @override
  Widget build(BuildContext context) {
    final ink = PollStyle.of(context).ink;
    return Container(
      width: PollStyle.markerSize,
      height: PollStyle.markerSize,
      decoration: BoxDecoration(
        color: isChosen ? ink.check : null,
        shape: isSquare ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: isSquare ? _squareRadius : null,
        border: isChosen
            ? null
            : Border.all(color: ink.accent, width: _ringWidth),
      ),
      child: isChosen
          ? Icon(Icons.check_rounded, size: _checkSize, color: ink.onCheck)
          : null,
    );
  }
}
