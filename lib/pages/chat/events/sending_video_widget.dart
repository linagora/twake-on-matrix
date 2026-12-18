import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:twake_chat/pages/chat/events/message_content_style.dart';
import 'package:twake_chat/presentation/mixins/play_video_action_mixin.dart';
import 'package:twake_chat/presentation/model/chat/upload_file_ui_state.dart';
import 'package:twake_chat/presentation/model/file/display_image_info.dart';
import 'package:twake_chat/utils/extension/build_context_extension.dart';
import 'package:twake_chat/utils/extension/image_provider_extension.dart';
import 'package:twake_chat/utils/extension/image_size_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/widgets/mixins/upload_file_mixin.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/widgets/blur_hash_background.dart';
import 'package:matrix/matrix.dart';

class SendingVideoWidget extends StatefulWidget {
  final Event event;

  final DisplayImageInfo displayImageInfo;

  final double? bubbleWidth;

  const SendingVideoWidget({
    super.key,
    required this.event,
    required this.displayImageInfo,
    this.bubbleWidth,
  });

  @override
  State<SendingVideoWidget> createState() => _SendingVideoWidgetState();
}

class _SendingVideoWidgetState extends State<SendingVideoWidget>
    with PlayVideoActionMixin, UploadFileMixin {
  @override
  Event get event => widget.event;

  late DisplayImageInfo _displayImageInfo;
  Uint8List? _thumbnailBytes;

  @override
  void initState() {
    super.initState();
    _displayImageInfo = widget.displayImageInfo;
    _loadThumbnail();
  }

  Future<void> _loadThumbnail() async {
    final thumbnail = await widget.event.getPlaceholderMatrixImageFile(
      uploadManager,
    );
    if (thumbnail == null || !mounted) return;

    try {
      final codec = await ui.instantiateImageCodec(thumbnail.bytes);
      try {
        final frame = await codec.getNextFrame();
        final image = frame.image;
        final realSize = Size(image.width.toDouble(), image.height.toDouble());
        image.dispose();

        if (!mounted) return;

        setState(() {
          _thumbnailBytes = thumbnail.bytes;
          _displayImageInfo = realSize.getDisplayImageInfo(context);
        });
      } finally {
        codec.dispose();
      }
    } catch (e) {
      Logs().w('Failed to decode video thumbnail: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final imageWidth = _displayImageInfo.size.width;
    final imageHeight = _displayImageInfo.size.height;
    final maxWidth =
        MessageContentStyle.combinedBubbleImageWidthWithBubbleMaxWidget(
          bubbleImageWidget: imageWidth,
          bubbleMaxWidth: widget.bubbleWidth ?? 0,
        );
    final bubbleHeight = MessageContentStyle.videoBubbleHeight(imageHeight);

    return ClipRRect(
      borderRadius: MessageContentStyle.borderRadiusBubble,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: maxWidth,
            height: bubbleHeight,
            child: const BlurHashBackground(
              hash: MessageContentStyle.defaultBlurHash,
            ),
          ),
          if (_thumbnailBytes != null)
            Image(
              image: MemoryImage(_thumbnailBytes!).resizeToFit(
                cacheWidth: context.getCacheSize(
                  MessageContentStyle.imageBubbleWidth(imageWidth),
                ),
                cacheHeight: context.getCacheSize(bubbleHeight),
              ),
              width: MessageContentStyle.imageBubbleWidth(imageWidth),
              height: bubbleHeight,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            ),
          ...switch (event.status) {
            EventStatus.error => [
              IconButton(
                onPressed: onRetryUpload,
                icon: Icon(Icons.refresh, color: colorScheme.primary, size: 24),
                padding: const EdgeInsets.all(4),
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerLowest,
                  shape: const CircleBorder(),
                ),
              ),
            ],
            _ => [
              Container(
                width: MessageContentStyle.videoCenterButtonSize,
                height: MessageContentStyle.videoCenterButtonSize,
                decoration: const BoxDecoration(
                  color: MessageContentStyle.backgroundColorCenterButton,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.close,
                  color: MessageContentStyle.onMediaColor,
                  size: MessageContentStyle.iconInsideVideoButtonSize,
                ),
              ),
              ValueListenableBuilder(
                valueListenable: uploadFileStateNotifier,
                builder: (context, state, child) {
                  int? receive, total;
                  double? progress;
                  if (state is UploadingFileUIState) {
                    receive = state.receive;
                    total = state.total;
                  }
                  if (receive != null && total != null && total > 0) {
                    progress = receive / total;
                  }
                  return InkWell(
                    onTap: () {
                      if (state is UploadFileSuccessUIState) {
                        return;
                      }
                      uploadManager.cancelUpload(event);
                    },
                    child: SizedBox(
                      width: MessageContentStyle.videoCenterButtonSize,
                      height: MessageContentStyle.videoCenterButtonSize,
                      child: CircularProgressIndicator(
                        strokeWidth: MessageContentStyle.strokeVideoWidth,
                        color: MessageContentStyle.onMediaColor,
                        value: progress,
                      ),
                    ),
                  );
                },
              ),
            ],
          },
        ],
      ),
    );
  }
}

enum SendingVideoStatus { sending, sent, error }
