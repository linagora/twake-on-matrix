import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';
import 'package:twake_chat/pages/image_viewer/image_viewer.dart';
import 'package:twake_chat/presentation/model/chat/upload_file_ui_state.dart';
import 'package:twake_chat/presentation/model/file/display_image_info.dart';
import 'package:twake_chat/utils/extension/build_context_extension.dart';
import 'package:twake_chat/utils/extension/image_provider_extension.dart';
import 'package:twake_chat/utils/dismissible_media_view.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/hero_page_route.dart';
import 'package:twake_chat/widgets/mixins/upload_file_mixin.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/widgets/blur_hash_background.dart';
import 'package:matrix/matrix.dart' hide Visibility;

class SendingImageInfoWidget extends StatefulWidget {
  const SendingImageInfoWidget({
    super.key,
    required this.matrixFile,
    required this.event,
    required this.displayImageInfo,
    this.onTapPreview,
    this.bubbleWidth,
  });

  final MatrixImageFile matrixFile;

  final Event event;

  final void Function()? onTapPreview;

  final DisplayImageInfo displayImageInfo;

  final double? bubbleWidth;

  @override
  State<SendingImageInfoWidget> createState() => _SendingImageInfoWidgetState();
}

class _SendingImageInfoWidgetState extends State<SendingImageInfoWidget>
    with UploadFileMixin {
  @override
  Event get event => widget.event;

  @override
  void dispose() {
    sendingFileProgressNotifier.dispose();
    super.dispose();
  }

  final ValueNotifier<double> sendingFileProgressNotifier = ValueNotifier(0);

  Future<void> _onTap(BuildContext context) async {
    if (!widget.event.status.isSent) {
      if (uploadFileStateNotifier.value is UploadFileFailedUIState) {
        await onRetryUpload();
      }
      return;
    }
    if (widget.onTapPreview != null) {
      await Navigator.of(context, rootNavigator: PlatformInfos.isDesktop).push(
        HeroPageRoute(
          builder: (context) {
            return DismissibleMediaView(
              itemBuilder: ImageViewer(event: widget.event),
            );
          },
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final imageWidth = MessageContentStyle.imageBubbleWidth(
      widget.displayImageInfo.size.width,
    );
    final imageHeight = MessageContentStyle.imageBubbleHeight(
      widget.displayImageInfo.size.height,
    );
    final bubbleWidth =
        MessageContentStyle.combinedBubbleImageWidthWithBubbleMaxWidget(
          bubbleImageWidget: imageWidth,
          bubbleMaxWidth: widget.bubbleWidth ?? 0,
        );
    if (widget.event.status == EventStatus.sent ||
        widget.event.status == EventStatus.synced) {
      sendingFileProgressNotifier.value = 1;
    }

    return Hero(
      tag: widget.event.eventId,
      child: _SendingImageInfoOverlay(
        sendingFileProgressNotifier: sendingFileProgressNotifier,
        uploadFileStateNotifier: uploadFileStateNotifier,
        builder: (progress, uploadState, child) {
          final hasError = uploadState is UploadFileFailedUIState;
          return Stack(
            alignment: Alignment.center,
            children: [
              child!,
              if (progress != 1 || hasError) ...[
                if (!hasError && progress != 1)
                  const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: MessageContentStyle.onMediaColor,
                  ),
                if (hasError)
                  IconButton(
                    onPressed: onRetryUpload,
                    icon: Icon(
                      Icons.refresh,
                      color: colorScheme.primary,
                      size: 24,
                    ),
                    padding: const EdgeInsets.all(4),
                    style: IconButton.styleFrom(
                      backgroundColor: colorScheme.surfaceContainerLowest,
                      shape: const CircleBorder(),
                    ),
                  )
                else if (uploadState is! UploadFileSuccessUIState &&
                    progress != 1)
                  InkWell(
                    child: const Icon(
                      Icons.close,
                      color: MessageContentStyle.onMediaColor,
                    ),
                    onTap: () {
                      uploadManager.cancelUpload(widget.event);
                    },
                  ),
              ],
            ],
          );
        },
        child: Material(
          borderRadius: MessageContentStyle.borderRadiusBubble,
          child: InkWell(
            onTap: () => _onTap(context),
            child: ClipRRect(
              borderRadius: MessageContentStyle.borderRadiusBubble,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: bubbleWidth,
                    height: imageHeight,
                    child: BlurHashBackground(
                      hash:
                          widget.event.blurHash ??
                          AppConfig.defaultImageBlurHash,
                    ),
                  ),
                  if (widget.matrixFile.bytes.isNotEmpty)
                    Image(
                      image: MemoryImage(widget.matrixFile.bytes).resizeToFit(
                        cacheWidth: context.getCacheSize(
                          widget.displayImageInfo.size.width,
                        ),
                        cacheHeight: context.getCacheSize(
                          widget.displayImageInfo.size.height,
                        ),
                      ),
                      width: imageWidth,
                      height: imageHeight,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.none,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SendingImageInfoOverlay extends StatelessWidget {
  const _SendingImageInfoOverlay({
    required this.sendingFileProgressNotifier,
    required this.uploadFileStateNotifier,
    required this.builder,
    required this.child,
  });

  final ValueNotifier<double> sendingFileProgressNotifier;
  final ValueNotifier<UploadFileUIState> uploadFileStateNotifier;
  final Widget Function(
    double progress,
    UploadFileUIState uploadState,
    Widget? child,
  )
  builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: sendingFileProgressNotifier,
      builder: (context, progress, child) {
        return ValueListenableBuilder(
          valueListenable: uploadFileStateNotifier,
          builder: (context, uploadState, child) {
            return builder(progress, uploadState, child);
          },
          child: this.child,
        );
      },
    );
  }
}
