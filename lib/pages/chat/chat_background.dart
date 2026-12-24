import 'package:twake_chat/pages/chat/chat_view_body_style.dart';
import 'package:flutter/material.dart';

class ChatBackground extends StatelessWidget {
  const ChatBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: ChatViewBodyStyle.backgroundColorOf(context),
            ),
          ),
          const Positioned.fill(child: _BackgroundImage()),
        ],
      ),
    );
  }
}

class _BackgroundImage extends StatelessWidget {
  const _BackgroundImage();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: AssetImage(ChatViewBodyStyle.imageBackground(context)),
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
