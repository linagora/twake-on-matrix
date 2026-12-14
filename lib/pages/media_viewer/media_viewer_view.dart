import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/download_video_widget.dart';
import 'package:twake_chat/pages/image_viewer/image_viewer.dart';
import 'package:twake_chat/pages/image_viewer/media_viewer_app_bar.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer.dart';
import 'package:twake_chat/utils/extension/build_context_extension.dart';
import 'package:twake_chat/utils/extension/value_notifier_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/pinch_detector.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:matrix/matrix.dart';

class MediaViewerView extends StatelessWidget {
  const MediaViewerView({super.key, required this.controller});

  final MediaViewerController controller;

  @override
  Widget build(BuildContext context) {
    final pageView = PageView.builder(
      controller: controller.pageController,
      physics: controller.scrollPhysics,
      onPageChanged: controller.onPageChanged,
      itemCount: controller.mediaEvents.length,
      // Newer photos are added in front, so a page has to follow its event.
      findChildIndexCallback: (key) {
        final eventId = (key as ValueKey<String>).value;
        final index = controller.mediaEvents.indexWhere(
          (event) => event.eventId == eventId,
        );
        return index < 0 ? null : index;
      },
      itemBuilder: (context, index) {
        final event = controller.mediaEvents[index];
        final key = ValueKey(event.eventId);
        if (event.messageType == MessageTypes.Image) {
          return ImageViewer(
            key: key,
            event: event,
            showAppBar: false,
            onZoomChanged: controller.onImageZoomChanged,
          );
        }

        if (event.messageType == MessageTypes.Video) {
          return DownloadVideoWidget(key: key, event: event, showAppBar: false);
        }

        if (event.type == EventTypes.Encrypted) {
          return Center(key: key, child: Text(L10n.of(context)!.encrypted));
        }

        return SizedBox(key: key);
      },
    );

    final appBar = ValueListenableBuilder(
      valueListenable: controller.showAppBarAndPreview,
      builder: (context, show, child) {
        if (!show) return const SizedBox();

        return child ?? const SizedBox();
      },
      child: ValueListenableBuilder(
        valueListenable: controller.currentPage,
        builder: (context, page, child) {
          if (page == -1) return const SizedBox();

          return Material(
            type: MaterialType.transparency,
            child: MediaViewerAppBar(event: controller.mediaEvents[page]),
          );
        },
      ),
    );

    final toggleAppBarAndPreviewOverlay = ValueListenableBuilder(
      valueListenable: controller.currentPage,
      builder: (context, page, child) {
        if (page == -1) return const SizedBox();

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: controller.mediaEvents[page].messageType == MessageTypes.Video
              ? null
              : controller.showAppBarAndPreview.toggle,
        );
      },
    );

    final previewer = ValueListenableBuilder(
      valueListenable: controller.showAppBarAndPreview,
      builder: (context, show, child) {
        return IgnorePointer(
          ignoring: !show,
          child: Opacity(opacity: show ? 1 : 0, child: child),
        );
      },
      child: SizedBox(
        height: 46,
        child: ListView.separated(
          controller: controller.thumbnailController,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          scrollDirection: Axis.horizontal,
          itemCount: controller.mediaEvents.length,
          separatorBuilder: (_, __) => const SizedBox(width: 2),
          itemBuilder: (context, index) {
            return ValueListenableBuilder(
              valueListenable: controller.currentPage,
              builder: (context, page, child) {
                return DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: page == index
                          ? LinagoraSysColors.material().primary
                          : LinagoraSysColors.material().onPrimary,
                      width: 2,
                    ),
                  ),
                  child: child,
                );
              },
              child: GestureDetector(
                onTap: () {
                  controller.pageController.jumpToPage(index);
                },
                child: Container(
                  width: 44,
                  padding: const EdgeInsets.all(2),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final event = controller.mediaEvents[index];
                      final cacheSize = context.getCoverCacheSize(
                        source: event.getOriginalResolution(),
                        box: constraints.biggest,
                      );
                      return MxcImage(
                        key: ValueKey(event.eventId),
                        event: event,
                        fit: BoxFit.cover,
                        enableHeroAnimation: false,
                        cacheWidth: cacheSize.width,
                        cacheHeight: cacheSize.height,
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    return Stack(
      children: [
        PinchDetector(
          onPinchChanged: controller.onPinchChanged,
          child: pageView,
        ),
        Positioned.fill(child: toggleAppBarAndPreviewOverlay),
        appBar,
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: SafeArea(child: previewer),
        ),
      ],
    );
  }
}
