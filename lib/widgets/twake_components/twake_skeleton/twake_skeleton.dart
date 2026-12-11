import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:twake_chat/widgets/twake_components/twake_skeleton/twake_skeleton_style.dart';

/// A placeholder in the shape of content that is loading.
///
/// Lay out skeletonizer `Bone`s in [child] with the proportions of the real
/// content; one light band sweeps across all of them. The sweep stops under
/// the platform's reduce-motion setting. Screen readers hear [semanticsLabel]
/// once instead of the bones.
class TwakeSkeleton extends StatelessWidget {
  final Widget child;

  /// What a screen reader says, such as "Loading".
  final String? semanticsLabel;

  const TwakeSkeleton({super.key, required this.child, this.semanticsLabel});

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      label: semanticsLabel,
      container: true,
      child: ExcludeSemantics(
        child: Skeletonizer(
          effect: reduceMotion
              ? SolidColorEffect(color: TwakeSkeletonStyle.boneColor(context))
              : ShimmerEffect(
                  baseColor: TwakeSkeletonStyle.boneColor(context),
                  highlightColor: TwakeSkeletonStyle.highlightColor(context),
                  duration: TwakeSkeletonStyle.period,
                ),
          child: child,
        ),
      ),
    );
  }
}
