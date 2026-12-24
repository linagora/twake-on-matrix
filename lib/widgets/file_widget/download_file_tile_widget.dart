import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_progress.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';
import 'package:twake_chat/presentation/model/chat/downloading_state_presentation_model.dart';
import 'package:twake_chat/utils/extension/mime_type_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/widgets/file_widget/base_file_tile_widget.dart';
import 'package:twake_chat/widgets/file_widget/circular_loading_download_widget.dart';
import 'package:twake_chat/widgets/file_widget/file_tile_widget.dart';
import 'package:twake_chat/widgets/file_widget/message_file_tile_style.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_drive_attachment_extension.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

class DownloadFileTileWidget extends StatelessWidget {
  const DownloadFileTileWidget({
    super.key,
    this.style = const MessageFileTileStyle(),
    required this.mimeType,
    required this.filename,
    this.highlightText,
    this.fileType,
    this.sizeString,
    required this.downloadFileStateNotifier,
    this.onCancelDownload,
    this.ownMessage = false,
    this.hasError = false,
    this.event,
    this.canTapTaskCards = true,
  });

  final TwakeMimeType mimeType;
  final String filename;
  final MessageFileTileStyle style;
  final String? highlightText;
  final String? sizeString;
  final String? fileType;
  final ValueNotifier<DownloadPresentationState> downloadFileStateNotifier;
  final VoidCallback? onCancelDownload;
  final bool hasError;
  final bool ownMessage;
  final Event? event;
  final bool canTapTaskCards;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: style.paddingFileTileAll,
          decoration: ShapeDecoration(
            color: style.backgroundColor(context, ownMessage: ownMessage),
            shape: RoundedRectangleBorder(borderRadius: style.borderRadius),
          ),
          child: Row(
            crossAxisAlignment: style.crossAxisAlignment,
            children: [
              ValueListenableBuilder(
                valueListenable: downloadFileStateNotifier,
                builder: (context, downloadFileState, child) {
                  double? downloadProgress;
                  if (downloadFileState is DownloadingPresentationState) {
                    if (downloadFileState.total == null ||
                        downloadFileState.receive == null) {
                      downloadProgress = null;
                    } else {
                      downloadProgress =
                          downloadFileState.receive! / downloadFileState.total!;
                    }
                  } else if (downloadFileState
                      is NotDownloadPresentationState) {
                    downloadProgress = 0;
                  }
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        margin: style.marginDownloadIcon,
                        width: style.iconSize,
                        height: style.iconSize,
                        decoration: BoxDecoration(
                          color: style.iconBackgroundColor(
                            hasError: hasError,
                            context: context,
                          ),
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (downloadProgress != 0 && !hasError)
                        SizedBox(
                          width: style.circularProgressLoadingSize,
                          height: style.circularProgressLoadingSize,
                          child: CircularLoadingDownloadWidget(
                            style: style,
                            downloadProgress: downloadProgress,
                          ),
                        ),
                      Container(
                        width: style.downloadIconSize,
                        decoration: BoxDecoration(
                          color: style.iconBackgroundColor(
                            hasError: hasError,
                            context: context,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          hasError
                              ? Icons.error_outline
                              : downloadProgress == 0
                              ? Icons.arrow_downward
                              : Icons.close,
                          key: ValueKey(downloadProgress),
                          color: Theme.of(context).colorScheme.surface,
                          size: style.downloadIconSize,
                        ),
                      ),
                      InkWell(
                        onTap: onCancelDownload,
                        mouseCursor: SystemMouseCursors.click,
                        child: SizedBox(
                          width: style.downloadIconSize * 1.5,
                          height: style.downloadIconSize * 1.5,
                        ),
                      ),
                      DriveSaveSpinner.leading(event?.driveAttachment),
                    ],
                  );
                },
              ),
              style.paddingRightIcon,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    const SizedBox(height: 4.0),
                    FileNameText(
                      filename: filename,
                      highlightText: highlightText,
                      style: style,
                    ),
                    Row(
                      children: [
                        if (sizeString != null)
                          TextInformationOfFile(
                            value: sizeString!,
                            style: style.textInformationStyle(context),
                            downloadFileStateNotifier:
                                downloadFileStateNotifier,
                          ),
                        TextInformationOfFile(
                          value: " · ",
                          style: style.textInformationStyle(context),
                        ),
                        Flexible(
                          child: TextInformationOfFile(
                            value: mimeType.getFileType(
                              context,
                              fileType: fileType,
                            ),
                            style: style.textInformationStyle(context),
                          ),
                        ),
                      ],
                    ),
                    style.paddingBottomText,
                  ],
                ),
              ),
            ],
          ),
        ),
        if (event != null &&
            event!.isCaptionModeOrReply() &&
            event!.isBodyDiffersFromFilename()) ...[
          const SizedBox(height: 8.0),
          MouseRegion(
            cursor: SystemMouseCursors.copy,
            child: TwakeLinkPreview(
              key: ValueKey('TwakeLinkPreview%${event!.eventId}%'),
              event: event!,
              localizedBody: event!.body,
              ownMessage: ownMessage,
              fontSize: AppConfig.messageFontSize * AppConfig.fontSizeFactor,
              linkStyle: MessageContentStyle.linkStyleMessageContent(context),
              richTextStyle: event!.getMessageTextStyle(context),
              canTapTaskCards: canTapTaskCards,
            ),
          ),
        ],
      ],
    );
  }
}
