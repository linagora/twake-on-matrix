import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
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
    required this.onTapEnded,
  });

  final Poll poll;
  final PollOptionResult option;
  final ValueChanged<String> onChoose;
  final VoidCallback onTapEnded;

  bool get _isChosen => poll.ownOptionIds.contains(option.id);

  VoidCallback? get _onTap {
    if (poll.canVote) return () => onChoose(option.id);
    if (poll.isEnded) return onTapEnded;
    return null;
  }

  bool get _showsBar => poll.isEnded && poll.showsResults;

  double get _share => poll.totalVotes == 0
      ? 0
      : (option.votes / poll.totalVotes).clamp(0.0, 1.0);

  bool get _isLeader =>
      _showsBar &&
      option.votes > 0 &&
      poll.options.every((other) => other.votes <= option.votes);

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
      button: !poll.isEnded,
      enabled: poll.canVote,
      label: option.text,
      value: _semanticsValue(L10n.of(context)!),
      selected: multiple ? null : _isChosen,
      checked: multiple ? _isChosen : null,
      onTap: poll.isEnded ? null : _onTap,
      child: ExcludeSemantics(
        child: _OptionSurface(
          tapKey: ValueKey('poll_option_${option.id}'),
          look: (
            isChosen: _isChosen,
            isEnded: poll.isEnded,
            barShare: _showsBar ? _share : null,
          ),
          onTap: _onTap,
          child: _OptionRow(
            poll: poll,
            option: option,
            isChosen: _isChosen,
            isLeader: _isLeader,
          ),
        ),
      ),
    );
  }
}

typedef _SurfaceLook = ({bool isChosen, bool isEnded, double? barShare});

class _OptionSurface extends StatelessWidget {
  const _OptionSurface({
    required this.tapKey,
    required this.look,
    required this.onTap,
    required this.child,
  });

  final Key tapKey;
  final _SurfaceLook look;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = PollStyle.of(context);
    if (look.isEnded) {
      return _surface(
        background: style.endedBackground,
        side: BorderSide.none,
        content: _withBar(style.endedBar),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: look.isChosen ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : PollStyle.colorDuration,
      curve: PollStyle.colorCurve,
      child: Padding(padding: PollStyle.rowPadding, child: child),
      builder: (context, chosenAmount, content) {
        final colors = style.rowColors(chosenAmount);
        return _surface(
          background: colors.background,
          side: BorderSide(
            color: colors.border,
            width: PollStyle.rowBorderWidth,
          ),
          content: content!,
        );
      },
    );
  }

  Widget _withBar(Color barColor) {
    final padded = Padding(padding: PollStyle.rowPadding, child: child);
    final share = look.barShare;
    if (share == null) return padded;
    return Stack(
      children: [
        Positioned.fill(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: share,
              heightFactor: 1,
              child: ColoredBox(color: barColor),
            ),
          ),
        ),
        padded,
      ],
    );
  }

  Widget _surface({
    required Color background,
    required BorderSide side,
    required Widget content,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: PollStyle.rowRadius,
      side: side,
    );
    return Material(
      color: background,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: tapKey,
        customBorder: shape,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: PollStyle.rowMinHeight),
          child: content,
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.poll,
    required this.option,
    required this.isChosen,
    required this.isLeader,
  });

  final Poll poll;
  final PollOptionResult option;
  final bool isChosen;
  final bool isLeader;

  @override
  Widget build(BuildContext context) {
    final textStyle = LinagoraTextStyle.material();
    final ink = PollStyle.of(context).ink;
    return Row(
      children: [
        _Marker(
          isChosen: isChosen,
          isSquare: poll.allowsMultipleAnswers,
          showsRing: !poll.isEnded,
        ),
        const SizedBox(width: PollStyle.rowGap),
        Expanded(
          child: Text(
            option.text,
            style: textStyle.bodyLarge.copyWith(
              color: ink.label,
              fontWeight: isLeader ? FontWeight.bold : null,
            ),
          ),
        ),
        if (poll.showsResults) ...[
          const SizedBox(width: PollStyle.rowGap),
          Text(
            '${option.votes}',
            style: textStyle.labelLarge.copyWith(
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
  const _Marker({
    required this.isChosen,
    required this.isSquare,
    required this.showsRing,
  });

  static const _squareRadius = BorderRadius.all(Radius.circular(6));
  static const _ringWidth = 1.6;
  static const _checkSize = 16.0;

  final bool isChosen;
  final bool isSquare;
  final bool showsRing;

  @override
  Widget build(BuildContext context) {
    if (!isChosen && !showsRing) {
      return const SizedBox.square(dimension: PollStyle.markerSize);
    }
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
