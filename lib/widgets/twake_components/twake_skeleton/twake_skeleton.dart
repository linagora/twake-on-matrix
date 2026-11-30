import 'package:flutter/material.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton_style.dart';

/// A placeholder in the shape of content that is loading.
///
/// Lay out [TwakeSkeletonBone]s in [child] with the proportions of the real
/// content; one light band sweeps across all of them. The sweep stops under
/// the platform's reduce-motion setting. Screen readers hear [semanticsLabel]
/// once instead of the bones.
class TwakeSkeleton extends StatefulWidget {
  final Widget child;

  /// What a screen reader says, such as "Loading".
  final String? semanticsLabel;

  const TwakeSkeleton({super.key, required this.child, this.semanticsLabel});

  @override
  State<TwakeSkeleton> createState() => _TwakeSkeletonState();
}

class _TwakeSkeletonState extends State<TwakeSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: TwakeSkeletonStyle.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.semanticsLabel,
      container: true,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          child: widget.child,
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) => _gradient(
              _controller.value,
            ).createShader(bounds, textDirection: Directionality.of(context)),
            child: child,
          ),
        ),
      ),
    );
  }

  LinearGradient _gradient(double progress) {
    // The band starts one width before the box and ends one width after it.
    return LinearGradient(
      colors: const [
        TwakeSkeletonStyle.boneColor,
        TwakeSkeletonStyle.highlightColor,
        TwakeSkeletonStyle.boneColor,
      ],
      stops: const [0.35, 0.5, 0.65],
      transform: _SlideGradient(progress * 3 - 1),
    );
  }
}

class _SlideGradient extends GradientTransform {
  final double offset;

  const _SlideGradient(this.offset);

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final dx = textDirection == TextDirection.rtl ? -offset : offset;
    return Matrix4.translationValues(bounds.width * dx, 0, 0);
  }
}

enum _BoneShape { line, circle, rect }

/// One grey shape inside a [TwakeSkeleton].
class TwakeSkeletonBone extends StatelessWidget {
  final _BoneShape _shape;
  final double? width;
  final double? height;
  final double? radius;

  /// A line of text. Null [height] takes the line height, null [width] fills
  /// the parent.
  const TwakeSkeletonBone.line({super.key, this.width, this.height})
    : _shape = _BoneShape.line,
      radius = null;

  /// An avatar.
  const TwakeSkeletonBone.circle({super.key, required double size})
    : _shape = _BoneShape.circle,
      width = size,
      height = size,
      radius = null;

  /// A media, a bubble or a card.
  const TwakeSkeletonBone.rect({
    super.key,
    this.width,
    required this.height,
    this.radius,
  }) : _shape = _BoneShape.rect;

  @override
  Widget build(BuildContext context) {
    final isCircle = _shape == _BoneShape.circle;
    return Container(
      width: width,
      height: height ?? TwakeSkeletonStyle.lineHeight,
      decoration: BoxDecoration(
        color: TwakeSkeletonStyle.boneColor,
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle
            ? null
            : BorderRadius.circular(radius ?? TwakeSkeletonStyle.radius),
      ),
    );
  }
}
