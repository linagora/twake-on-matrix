import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:twake_chat/data/memory/mxc_image_cache_manager.dart';
import 'package:twake_chat/pages/image_viewer/image_viewer.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer.dart';
import 'package:twake_chat/presentation/enum/chat/media_viewer_popup_result_enum.dart';
import 'package:twake_chat/presentation/extensions/media_thumbnail_extension.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/extension/build_context_extension.dart';
import 'package:twake_chat/utils/extension/image_provider_extension.dart';
import 'package:twake_chat/utils/extension/mime_type_extension.dart';
import 'package:twake_chat/utils/dismissible_media_view.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:twake_chat/utils/image_download_queue.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/shared_image_downloads.dart';
import 'package:twake_chat/widgets/hero_page_route.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_avif/flutter_avif.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/themes.dart';

typedef EventId = String;
typedef ImageData = Uint8List;

class MxcImage extends ConsumerStatefulWidget {
  final Uri? uri;
  final Event? event;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final bool isThumbnail;
  final bool animated;
  final Duration retryDuration;
  final Duration animationDuration;
  final Curve animationCurve;
  final ThumbnailMethod thumbnailMethod;
  final Widget Function(BuildContext context)? placeholder;
  final String? cacheKey;
  final bool rounded;
  final void Function()? onTapPreview;
  final void Function()? onTapSelectMode;
  final ImageData? imageData;
  final bool isPreview;
  final bool enableHeroAnimation;
  final bool heroFlightAtFullSize;

  /// Enable it if the image is stretched, and you don't want to resize it
  final bool noResize;

  /// Cache for screen locally, if null, use global cache
  final Map<EventId, ImageData>? cacheMap;

  final VoidCallback? closeRightColumn;

  final int? cacheWidth;

  final int? cacheHeight;

  final bool keepAlive;

  /// With [isThumbnail] false: the side, in pixels, of the thumbnail shown
  /// instead of an original that is heavy, not animated and not transparent.
  /// The memory cache keeps it apart from the original.
  final int? stillThumbnailSize;

  const MxcImage({
    this.uri,
    this.event,
    this.width,
    this.height,
    this.fit,
    this.placeholder,
    this.isThumbnail = true,
    this.animated = false,
    this.animationDuration = TwakeThemes.animationDuration,
    this.retryDuration = const Duration(seconds: 2),
    this.animationCurve = TwakeThemes.animationCurve,
    this.thumbnailMethod = ThumbnailMethod.scale,
    this.cacheKey,
    this.rounded = false,
    this.onTapPreview,
    this.onTapSelectMode,
    this.imageData,
    this.isPreview = false,
    this.cacheMap,
    this.noResize = false,
    this.closeRightColumn,
    this.cacheWidth,
    this.cacheHeight,
    this.enableHeroAnimation = true,
    this.heroFlightAtFullSize = false,
    this.keepAlive = false,
    this.stillThumbnailSize,
    super.key,
  });

  @override
  ConsumerState<MxcImage> createState() => _MxcImageState();
}

class _MxcImageState extends ConsumerState<MxcImage>
    with AutomaticKeepAliveClientMixin {
  static const String placeholderKey = 'placeholder';
  ImageData? _imageDataNoCache;
  bool isLoadDone = false;
  String? filePath;
  ImageDownloadTicket? _downloadTicket;
  SharedImageDownload? _download;

  ImageData? get _imageData {
    final cacheKey = widget.cacheKey;
    final image = cacheKey == null
        ? _imageDataNoCache
        : widget.cacheMap != null
        ? _imageDataFromLocalCache
        : _imageDataFromGlobalCache;
    return image;
  }

  ImageData? get _imageDataFromLocalCache =>
      widget.cacheKey != null && widget.cacheMap != null
      ? widget.cacheMap![widget.cacheKey]
      : null;

  ImageData? get _imageDataFromGlobalCache {
    final cacheKey = widget.cacheKey;
    if (cacheKey == null) return null;
    final cache = MxcImageCacheManager.instance;
    final thumbnailKey = _thumbnailKey;
    // The thumbnail first: it must not give way to the original, heavier to
    // decode, once another widget loads that one.
    final thumbnail = thumbnailKey == null
        ? null
        : cache.getImage(thumbnailKey);
    return thumbnail ?? cache.getImage(cacheKey);
  }

  String? get _thumbnailKey {
    final cacheKey = widget.cacheKey;
    final size = widget.stillThumbnailSize;
    return cacheKey == null || size == null
        ? null
        : MxcImageCacheManager.thumbnailKey(cacheKey, size);
  }

  set _imageData(ImageData? data) {
    if (data == null) return;
    final cacheKey = widget.cacheKey;
    if (cacheKey == null) {
      _imageDataNoCache = data;
    } else if (widget.cacheMap != null) {
      widget.cacheMap![cacheKey] = data;
    } else {
      final thumbnailKey = _loadedThumbnail ? _thumbnailKey : null;
      MxcImageCacheManager.instance.cacheImage(thumbnailKey ?? cacheKey, data);
    }
  }

  bool? _isCached;

  bool _loadedFromNetwork = false;

  bool _loadedThumbnail = false;

  Future<({Uint8List? imageData, String? filePath})> _load(
    BuildContext context,
  ) async {
    if (!context.mounted) return (imageData: null, filePath: null);
    final client = ref.read(activeMatrixClientProvider);
    final uri = widget.uri;
    final event = widget.event;

    if (uri != null) {
      if (client == null) return (imageData: null, filePath: null);
      final width = widget.width;
      final realWidth = width == null ? null : context.getCacheSize(width);
      final height = widget.height;
      final realHeight = height == null ? null : context.getCacheSize(height);

      final httpUri = widget.isThumbnail
          ? uri.getThumbnail(
              client,
              width: realWidth,
              height: realHeight,
              animated: widget.animated,
              method: widget.thumbnailMethod,
            )
          : uri.getDownloadLink(client);

      if (_isCached == null && widget.event != null) {
        final cachedData = await client.database.getFile(httpUri);
        if (cachedData != null) {
          _isCached = true;
          return (imageData: cachedData, filePath: null);
        }
        _isCached = false;
      }

      final stillSize = widget.stillThumbnailSize;
      final response = await _get(
        httpUri,
        thumbnail: widget.isThumbnail || stillSize == null
            ? null
            : uri.getThumbnail(
                client,
                width: stillSize,
                height: stillSize,
                method: ThumbnailMethod.scale,
              ),
      );
      if (response.statusCode != 200) {
        if (response.statusCode == 404) {
          return (imageData: null, filePath: null);
        }
        throw Exception();
      }
      final remoteData = response.bodyBytes;
      _loadedFromNetwork = true;

      if (widget.event != null) {
        await client.database.storeFile(httpUri, remoteData, 0);
      }

      return (imageData: remoteData, filePath: null);
    }

    if (event != null) {
      try {
        final fileInfo = await event.getFileInfo(
          getThumbnail: widget.isThumbnail,
          progressCallback: (_, _) => _loadedFromNetwork = true,
        );
        Logs().d('MxcImage::Downloaded get file info = $fileInfo');
        if (fileInfo != null) {
          return (imageData: fileInfo.bytes, filePath: fileInfo.filePath);
        }

        final matrixFile = await event.downloadAndDecryptAttachment(
          getThumbnail: widget.isThumbnail,
          onDownloadProgress: (_) => _loadedFromNetwork = true,
        );
        Logs().d(
          'MxcImage::Downloaded attachment name = ${matrixFile.name} - mimeType = ${matrixFile.mimeType} - bytes = ${matrixFile.bytes.length}',
        );
        if (_notImageOrVideo(matrixFile, event)) {
          return (imageData: null, filePath: null);
        }
        return (imageData: matrixFile.bytes, filePath: null);
      } catch (e) {
        Logs().e('MxcImage::Error while downloading image: $e');
        rethrow;
      }
    }

    return (imageData: null, filePath: null);
  }

  Future<http.Response> _get(Uri uri, {Uri? thumbnail}) async {
    final download = _download = SharedImageDownloads.instance.join(
      uri,
      thumbnail: thumbnail,
    );
    try {
      final response = await download.response;
      _loadedThumbnail = download.isThumbnail;
      return response;
    } finally {
      download.leave();
    }
  }

  bool _notImageOrVideo(MatrixFile matrixFile, Event event) =>
      !matrixFile.isImage() && !event.isVideoOrImage;

  Future<void> _tryLoad(BuildContext context) async {
    _imageData = widget.imageData;
    if (_imageData != null) {
      isLoadDone = true;
      filePath = null;
      setState(() {});
      return;
    }

    var shouldRetry = false;
    do {
      shouldRetry = false;

      // Acquire a slot from the shared download queue to prevent
      // dozens of image downloads/decodes from running simultaneously,
      // which causes OOM kills on iOS during fast scrolling.
      _releaseDownloadTicket();
      final ticket = ImageDownloadQueue.instance.acquire();
      _downloadTicket = ticket;

      final shouldProceed = await ticket.ready;
      if (!shouldProceed || !mounted) {
        if (shouldProceed) {
          ImageDownloadQueue.instance.release(ticket);
          _downloadTicket = null;
        }
        return;
      }

      // Another widget may have loaded the same image during the wait.
      if (_imageData != null) {
        isLoadDone = true;
        _releaseDownloadTicket();
        setState(() {});
        return;
      }

      try {
        final loadResult = await _load(context);
        isLoadDone = true;
        _imageData = loadResult.imageData;
        filePath = loadResult.filePath;
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted && !isLoadDone) {
          isLoadDone = true;
          shouldRetry = true;
        }
      } finally {
        _releaseDownloadTicket();
      }
    } while (shouldRetry);
  }

  void _releaseDownloadTicket() {
    final ticket = _downloadTicket;
    if (ticket == null) return;
    if (ticket.isActive) {
      ImageDownloadQueue.instance.release(ticket);
    } else {
      ticket.cancel();
    }
    _downloadTicket = null;
  }

  void _onTap(BuildContext context) async {
    if (widget.onTapPreview != null) {
      widget.onTapPreview!();
      _precacheFullSizeImage(context);
      final result =
          await Navigator.of(
            context,
            rootNavigator: PlatformInfos.isDesktop,
          ).push(
            HeroPageRoute(
              builder: (context) {
                return DismissibleMediaView(
                  itemBuilder: PlatformInfos.isMobile
                      ? MediaViewer(event: widget.event!)
                      : ImageViewer(event: widget.event!),
                );
              },
            ),
          );
      if (result == MediaViewerPopupResultEnum.closeRightColumnFlag) {
        widget.closeRightColumn?.call();
      }
    } else if (widget.onTapSelectMode != null) {
      widget.onTapSelectMode!();
      return;
    } else {
      return;
    }
  }

  Widget placeholder(BuildContext context) =>
      widget.placeholder?.call(context) ??
      const Center(
        key: Key(placeholderKey),
        child: CupertinoActivityIndicator(),
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _tryLoad(context);
      }
    });
  }

  @override
  void dispose() {
    _download?.leave();
    _releaseDownloadTicket();
    _imageDataNoCache = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    Widget imageWidget = widget.animated
        ? AnimatedSwitcher(
            duration: _loadedFromNetwork
                ? widget.animationDuration
                : Duration.zero,
            reverseDuration: widget.animationDuration,
            switchInCurve: widget.animationCurve,
            child: _buildImageWidget(context),
          )
        : _buildImageWidget(context);

    if (widget.event?.eventId != null && widget.enableHeroAnimation) {
      imageWidget = Hero(
        tag: widget.event!.eventId,
        flightShuttleBuilder: _fliesAtFullSize ? _fullSizeFlightShuttle : null,
        child: imageWidget,
      );
    }

    if (widget.isPreview) {
      return Material(
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          borderRadius: widget.rounded
              ? BorderRadius.circular(12.0)
              : BorderRadius.zero,
          onTap: widget.onTapPreview != null || widget.onTapSelectMode != null
              ? () => _onTap(context)
              : null,
          child: imageWidget,
        ),
      );
    } else {
      return imageWidget;
    }
  }

  bool get _fliesAtFullSize =>
      widget.heroFlightAtFullSize &&
      (widget.cacheWidth != null || widget.cacheHeight != null);

  ImageProvider? get _fullSizeImageProvider {
    if (widget.event?.mimeType == TwakeMimeTypeExtension.avifMimeType) {
      return null;
    }
    final path = filePath;
    if (path != null && path.isNotEmpty) return FileImage(File(path));
    final data = _imageData;
    return data == null ? null : MemoryImage(data);
  }

  void _precacheFullSizeImage(BuildContext context) {
    final provider = _fullSizeImageProvider;
    if (!_fliesAtFullSize || provider == null) return;
    unawaited(precacheImage(provider, context));
  }

  Widget _fullSizeFlightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final provider = _fullSizeImageProvider;
    if (flightDirection == HeroFlightDirection.push || provider == null) {
      return (toHeroContext.widget as Hero).child;
    }
    return ClipRRect(
      borderRadius: widget.rounded
          ? BorderRadius.circular(12.0)
          : BorderRadius.zero,
      child: Image(
        image: provider,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        filterQuality: FilterQuality.medium,
        frameBuilder: (context, child, frame, _) =>
            frame == null ? _buildImageWidget(context) : child,
        errorBuilder: (context, _, _) => _buildImageWidget(context),
      ),
    );
  }

  Widget _buildImageWidget(BuildContext context) {
    final needResize = widget.event != null && !widget.noResize;
    if (_imageData == null && filePath == null) {
      return placeholder(context);
    }
    return ClipRRect(
      key: Key('${_imageData.hashCode}'),
      borderRadius: widget.rounded
          ? BorderRadius.circular(12.0)
          : BorderRadius.zero,
      child: _ImageWidget(
        filePath: filePath,
        event: widget.event,
        data: _imageData,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        needResize: needResize,
        cacheWidth: widget.cacheWidth,
        cacheHeight: widget.cacheHeight,
        isThumbnail: widget.isThumbnail,
        imageErrorWidgetBuilder: (context, error, ___) {
          _isCached = false;
          _imageData = null;
          return placeholder(context);
        },
        placeholder: placeholder(context),
      ),
    );
  }

  @override
  bool get wantKeepAlive => widget.keepAlive;
}

class _ImageWidget extends StatefulWidget {
  final String? filePath;
  final Uint8List? data;
  final double? width;
  final Event? event;
  final double? height;
  final bool needResize;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder imageErrorWidgetBuilder;
  final int? cacheWidth;
  final int? cacheHeight;
  final bool isThumbnail;
  final Widget placeholder;

  const _ImageWidget({
    this.filePath,
    this.data,
    this.width,
    this.event,
    this.height,
    required this.needResize,
    this.fit,
    required this.imageErrorWidgetBuilder,
    this.cacheWidth,
    this.cacheHeight,
    required this.isThumbnail,
    required this.placeholder,
  });

  @override
  State<_ImageWidget> createState() => _ImageWidgetState();
}

class _ImageWidgetState extends State<_ImageWidget> {
  Future<MatrixImageFile?>? _thumbnailFuture;

  bool get _isVideoData {
    return widget.event?.messageType == MessageTypes.Video &&
        widget.data != null &&
        !widget.isThumbnail;
  }

  @override
  void initState() {
    super.initState();
    _initThumbnailIfNeeded();
  }

  @override
  void didUpdateWidget(_ImageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.data != oldWidget.data ||
        widget.event != oldWidget.event ||
        widget.isThumbnail != oldWidget.isThumbnail) {
      _initThumbnailIfNeeded();
    }
  }

  void _initThumbnailIfNeeded() {
    if (!_isVideoData) return;
    final matrixVideoFile = MatrixVideoFile(
      bytes: widget.data!,
      name:
          widget.event?.filename ??
          '${DateTime.now().millisecondsSinceEpoch}.mp4',
      mimeType: widget.event?.mimeType,
    );
    _thumbnailFuture = widget.event?.room.generateVideoThumbnail(
      matrixVideoFile,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isVideoData) {
      return FutureBuilder(
        future: _thumbnailFuture,
        builder: (context, snapshot) {
          if (snapshot.data == null) {
            return widget.placeholder;
          }

          return Image(
            image: MemoryImage(snapshot.data!.bytes).resizeToFit(
              cacheWidth: widget.cacheWidth != null
                  ? widget.cacheWidth!
                  : (widget.width != null && widget.needResize)
                  ? context.getCacheSize(widget.width!)
                  : null,
              cacheHeight: widget.cacheHeight != null
                  ? widget.cacheHeight!
                  : (widget.height != null && widget.needResize)
                  ? context.getCacheSize(widget.height!)
                  : null,
            ),
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            filterQuality: FilterQuality.medium,
            errorBuilder: widget.imageErrorWidgetBuilder,
          );
        },
      );
    }
    return widget.filePath != null && widget.filePath!.isNotEmpty
        ? _ImageNativeBuilder(
            filePath: widget.filePath,
            width: widget.width,
            height: widget.height,
            cacheWidth: widget.cacheWidth,
            needResize: widget.needResize,
            cacheHeight: widget.cacheHeight,
            fit: widget.fit,
            event: widget.event,
            imageErrorWidgetBuilder: widget.imageErrorWidgetBuilder,
          )
        : widget.data != null
        ? widget.event?.mimeType == TwakeMimeTypeExtension.avifMimeType
              ? AvifImage.memory(
                  widget.data!,
                  height: widget.height,
                  width: widget.width,
                  fit: BoxFit.cover,
                  errorBuilder: widget.imageErrorWidgetBuilder,
                )
              : Image(
                  image: MemoryImage(widget.data!).resizeToFit(
                    cacheWidth: widget.cacheWidth != null
                        ? widget.cacheWidth!
                        : (widget.width != null && widget.needResize)
                        ? context.getCacheSize(widget.width!)
                        : null,
                    cacheHeight: widget.cacheHeight != null
                        ? widget.cacheHeight!
                        : (widget.height != null && widget.needResize)
                        ? context.getCacheSize(widget.height!)
                        : null,
                  ),
                  width: widget.width,
                  height: widget.height,
                  fit: widget.fit,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: widget.imageErrorWidgetBuilder,
                )
        : const SizedBox.shrink();
  }
}

class _ImageNativeBuilder extends StatelessWidget {
  const _ImageNativeBuilder({
    this.filePath,
    this.width,
    this.height,
    this.cacheWidth,
    required this.needResize,
    this.cacheHeight,
    this.fit,
    required this.imageErrorWidgetBuilder,
    this.event,
  });

  final String? filePath;
  final Event? event;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final bool needResize;
  final int? cacheHeight;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder imageErrorWidgetBuilder;

  @override
  Widget build(BuildContext context) {
    if (event?.mimeType == TwakeMimeTypeExtension.avifMimeType) {
      return AvifImage.file(
        File(filePath!),
        height: height,
        width: width,
        fit: BoxFit.cover,
        errorBuilder: imageErrorWidgetBuilder,
      );
    }
    return Image(
      image: FileImage(File(filePath!)).resizeToFit(
        cacheWidth: cacheWidth != null
            ? cacheWidth!
            : (width != null && needResize)
            ? context.getCacheSize(width!)
            : null,
        cacheHeight: cacheHeight != null
            ? cacheHeight!
            : (height != null && needResize)
            ? context.getCacheSize(height!)
            : null,
      ),
      width: width,
      height: height,
      fit: fit,
      filterQuality: FilterQuality.medium,
      errorBuilder: imageErrorWidgetBuilder,
    );
  }
}
