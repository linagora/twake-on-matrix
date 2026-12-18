import 'package:flutter/material.dart';

class ChatDetailsGroupInfoBackgroundView extends StatelessWidget {
  const ChatDetailsGroupInfoBackgroundView({
    super.key,
    required this.animationController,
  });

  final AnimationController animationController;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: animationController.value),
          ],
        ),
      ),
    );
  }
}
