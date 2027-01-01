import 'dart:io';

import 'package:twake_chat/pages/chat/chat_view_body_style.dart';
import 'package:flutter/material.dart';

/// What the messages are drawn on: a pattern, or a plain colour in high
/// contrast.
class ChatBackground extends StatelessWidget {
  const ChatBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final isPlain = MediaQuery.highContrastOf(context);
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: isPlain
                  ? Theme.of(context).colorScheme.surface
                  : ChatViewBodyStyle.backgroundColorOf(context),
            ),
          ),
          if (!isPlain) const Positioned.fill(child: _BackgroundImage()),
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

/// The wallpaper saved on this device, over the [ChatBackground]. Hidden, not
/// forgotten, in high contrast.
class ChatWallpaper extends StatelessWidget {
  const ChatWallpaper(this.file, {super.key});

  final File file;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.highContrastOf(context)) return const SizedBox.shrink();
    return Image.file(
      file,
      width: double.infinity,
      height: double.infinity,
      cacheWidth:
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context))
              .round(),
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
  }
}
