import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/download/download_file_state.dart';
import 'package:twake_chat/domain/usecase/room/download_media_file_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/forward/forward.dart';
import 'package:twake_chat/pages/image_viewer/image_viewer_view.dart';
import 'package:twake_chat/presentation/model/pop_result_from_forward.dart';
import 'package:twake_chat/pages/image_viewer/image_viewer_style.dart';
import 'package:twake_chat/utils/image_zoom_scope.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

class ImageViewer extends StatefulWidget {
  final Event? event;
  final Uint8List? imageData;
  final String? filePath;
  final double? width;
  final double? height;
  final bool showAppBar;
  final void Function(bool isZoomed)? onZoomChanged;

  const ImageViewer({
    super.key,
    this.event,
    this.imageData,
    this.filePath,
    this.width,
    this.height,
    this.showAppBar = true,
    this.onZoomChanged,
  });

  @override
  ImageViewerController createState() => ImageViewerController();
}

class ImageViewerController extends State<ImageViewer> {
  TransformationController transformationController =
      TransformationController();
  TapDownDetails? tapDownDetails;
  final double zoomScale = 3;

  bool _isZoomed = false;
  ValueNotifier<bool>? _zoomScopeNotifier;

  late final ValueNotifier<bool> showAppbarPreview;

  Uint8List? bytes;

  Uint8List? thumbnailBytes;

  bool downloadFailed = false;

  final downloadMediaFileInteractor = getIt.get<DownloadMediaFileInteractor>();

  StreamSubscription? _downloadSubscription;

  StreamSubscription? _thumbnailSubscription;

  @override
  void initState() {
    super.initState();
    showAppbarPreview = ValueNotifier(widget.showAppBar);
    transformationController.addListener(_handleZoomChanged);
    if (widget.event != null) {
      handleDownloadFile(widget.event!);
      handleDownloadThumbnailFile(widget.event!);
    }
  }

  Future<void> handleDownloadFile(Event event) async {
    try {
      _downloadSubscription?.cancel();
      _downloadSubscription = downloadMediaFileInteractor
          .execute(event: event)
          .listen((state) {
            state.fold(
              (failure) {
                if (failure is DownloadMediaFileFailure) {
                  Logs().e('Error downloading file', failure.exception);
                }
                _showDownloadFailed();
              },
              (success) {
                if (success is DownloadMediaFileSuccess) {
                  if (success.fileInfo.bytes != null) {
                    setState(() {
                      bytes = success.fileInfo.bytes!;
                    });
                  } else if (success.fileInfo.filePath != null) {
                    _readDownloaded(
                      success.fileInfo.filePath!,
                      onRead: (data) => bytes = data,
                      onFailed: _showDownloadFailed,
                    );
                  }
                }
              },
            );
          });
    } catch (e) {
      Logs().e('Error downloading file', e);
    }
  }

  Future<void> _readDownloaded(
    String path, {
    required void Function(Uint8List data) onRead,
    VoidCallback? onFailed,
  }) async {
    try {
      final data = await File(path).readAsBytes();
      if (mounted) setState(() => onRead(data));
    } on FileSystemException catch (e, s) {
      Logs().w('Could not read the downloaded image', e, s);
      onFailed?.call();
    }
  }

  void _showDownloadFailed() {
    if (!mounted) return;
    setState(() {
      downloadFailed = true;
    });
    TwakeSnackBar.show(
      context,
      L10n.of(context)!.fileDownloadFailed,
      kind: TwakeToastKind.error,
    );
  }

  /// Starts the main download again after a failure.
  void retryDownload() {
    final event = widget.event;
    if (event == null) return;
    setState(() {
      downloadFailed = false;
    });
    handleDownloadFile(event);
  }

  Future<void> handleDownloadThumbnailFile(Event event) async {
    try {
      _thumbnailSubscription?.cancel();
      _thumbnailSubscription = downloadMediaFileInteractor
          .execute(event: event, getThumbnail: true)
          .listen((state) {
            state.fold(
              (failure) {
                if (failure is DownloadMediaFileFailure) {
                  Logs().e('Error downloading file', failure.exception);
                }
              },
              (success) {
                if (success is DownloadMediaFileSuccess) {
                  if (success.fileInfo.bytes != null) {
                    setState(() {
                      thumbnailBytes = success.fileInfo.bytes!;
                    });
                  } else if (success.fileInfo.filePath != null) {
                    _readDownloaded(
                      success.fileInfo.filePath!,
                      onRead: (data) => thumbnailBytes = data,
                    );
                  }
                }
              },
            );
          });
    } catch (e) {
      Logs().e('Error downloading file', e);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _zoomScopeNotifier = ImageZoomScope.maybeOf(context);
  }

  @override
  void dispose() {
    _downloadSubscription?.cancel();
    _thumbnailSubscription?.cancel();
    transformationController.removeListener(_handleZoomChanged);
    transformationController.dispose();
    showAppbarPreview.dispose();
    super.dispose();
  }

  void _handleZoomChanged() {
    final isZoomed =
        transformationController.value.getMaxScaleOnAxis() >
        ImageViewerStyle.minScaleInteractiveViewer;
    if (isZoomed == _isZoomed) return;
    _isZoomed = isZoomed;
    widget.onZoomChanged?.call(isZoomed);
    _zoomScopeNotifier?.value = isZoomed;
  }

  /// Forward this image to another room.
  void forwardAction() async {
    final content = widget.event?.content;
    final result = await showDialog(
      context: context,
      useSafeArea: false,
      useRootNavigator: false,
      builder: (c) => Forward(messages: [?content]),
    );
    if (result is PopResultFromForward) {
      Navigator.of(context).pop<PopResultFromForward>();
    }
  }

  static const maxScaleFactor = 1.5;

  /// Go back if user swiped it away
  void onInteractionEnds(ScaleEndDetails endDetails) {
    if (_isZoomed) return;
    if (PlatformInfos.usesTouchscreen == false) {
      if (endDetails.velocity.pixelsPerSecond.dy >
          MediaQuery.sizeOf(context).height * maxScaleFactor) {
        Navigator.of(context, rootNavigator: false).pop();
      }
    }
  }

  void onDoubleTap() {
    final position = tapDownDetails?.localPosition;
    if (position == null) return;

    final offset = Offset(
      position.dx * (1 - zoomScale),
      position.dy * (1 - zoomScale),
    );
    final zoomed = Matrix4.identity()
      ..translate(offset.dx, offset.dy)
      ..scale(zoomScale);

    final value = transformationController.value.isIdentity()
        ? zoomed
        : Matrix4.identity();
    transformationController.value = value;
  }

  void onDoubleTapDown(TapDownDetails details) {
    tapDownDetails = details;
  }

  @override
  Widget build(BuildContext context) => ImageViewerView(
    this,
    imageData: widget.imageData,
    filePath: widget.filePath,
    width: widget.width,
    height: widget.height,
  );
}
