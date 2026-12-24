import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';
import 'package:twake_chat/pages/chat/events/encrypted_content.dart';
import 'package:twake_chat/pages/chat/events/formatted_text_widget.dart';
import 'package:twake_chat/pages/chat/events/images_builder/message_content_image_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';
import 'package:twake_chat/pages/chat/events/message_upload_content.dart';
import 'package:twake_chat/pages/chat/events/message_video_download_content.dart';
import 'package:twake_chat/pages/chat/events/message_video_upload_content.dart';
import 'package:twake_chat/pages/chat/events/sending_video_widget.dart';
import 'package:twake_chat/pages/chat/events/unknown_content.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_progress.dart';
import 'package:twake_chat/pages/chat/optional_selection_container_disabled.dart';
import 'package:twake_chat/pages/meeting/widgets/meeting_content.dart';
import 'package:twake_chat/pages/poll/poll_send_state.dart';
import 'package:twake_chat/pages/poll/widgets/poll_content.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/presentation/model/file/display_image_info.dart';
import 'package:twake_chat/utils/extension/event_info_extension.dart';
import 'package:twake_chat/utils/extension/image_size_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/audio_event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/utils/url_launcher.dart';
import 'package:twake_chat/widgets/file_widget/message_file_tile_style.dart';
import 'package:twake_chat/widgets/mixins/handle_download_and_preview_file_mixin.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:matrix/matrix.dart' hide Visibility;

import 'audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/images_builder/media_album_bubble.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/media_album_context_extension.dart';
import 'package:twake_chat/pages/chat/events/images_builder/image_bubble.dart';
import 'cute_events.dart';
import 'map_bubble.dart';
import 'message_download_content.dart';
import 'sticker.dart';
import 'video_call_content.dart';
import 'package:twake_chat/utils/voip/video_call_helper.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_drive_attachment_extension.dart';

class MessageContent extends StatelessWidget
    with HandleDownloadAndPreviewFileMixin {
  final Event event;
  final Color textColor;
  final Widget endOfBubbleWidget;
  final void Function()? onTapPreview;
  final void Function()? onTapSelectMode;
  final bool ownMessage;
  final Timeline timeline;
  final double? textWidth;
  final String? videoCallBaseUrl;

  /// True on the thread screen.
  final bool inThread;

  const MessageContent(
    this.event, {
    super.key,
    required this.videoCallBaseUrl,
    required this.textColor,
    required this.endOfBubbleWidget,
    this.onTapPreview,
    this.onTapSelectMode,
    required this.ownMessage,
    required this.timeline,
    this.textWidth,
    this.inThread = false,
  });

  Widget _buildAlbumTile(
    BuildContext context,
    Event member, {
    required double width,
    required double height,
  }) {
    if (!member.status.isSent) return PendingImageTile(event: member);
    return DriveSaveProgress(
      attachment: member.driveAttachment,
      child: ImageBubble(
        member,
        maxSize: false,
        rounded: false,
        width: width,
        height: height,
        fit: BoxFit.cover,
        animated: true,
        onTapPreview: onTapPreview != null ? () {} : null,
        onTapSelectMode: () => onTapSelectMode?.call(),
      ),
    );
  }

  static PollSendState pollSendStateOf(EventStatus status) => switch (status) {
    EventStatus.error => PollSendState.failed,
    EventStatus.sending => PollSendState.sending,
    EventStatus.sent || EventStatus.synced => PollSendState.sent,
  };

  Widget _buildAlbum(BuildContext context, List<Event> members) {
    final album = OptionalSelectionContainerDisabled(
      isEnabled: PlatformInfos.isDesktop,
      child: MediaAlbumBubble<Event>(
        members: members,
        keyOf: (member) => member.transactionId ?? member.eventId,
        tileBuilder: _buildAlbumTile,
      ),
    );
    final captionEvent = members.last.getDisplayEventWithoutEditEvent(timeline);
    if (!captionEvent.isBodyDiffersFromFilename()) {
      return album;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        album,
        const SizedBox(height: 8),
        SizedBox(
          width: MediaAlbumBubble.widthFor(),
          child: TwakeLinkPreview(
            key: ValueKey('TwakeLinkPreview%${captionEvent.eventId}%'),
            event: captionEvent,
            localizedBody: captionEvent.body,
            ownMessage: ownMessage,
            fontSize: AppConfig.messageFontSize * AppConfig.fontSizeFactor,
            linkStyle: MessageContentStyle.linkStyleMessageContent(context),
            richTextStyle: captionEvent.getMessageTextStyle(context),
            canTapTaskCards: !_isSelecting,
          ),
        ),
      ],
    );
  }

  String? _removedNotice(BuildContext context) => event.redacted
      ? event.calcLocalizedBodyFallback(
          MatrixLocals(L10n.of(context)!),
          hideReply: true,
        )
      : null;

  bool get _isSelecting => onTapPreview == null && onTapSelectMode != null;

  VoidCallback? get _selectInsteadOfVote =>
      onTapPreview == null ? onTapSelectMode : null;

  @override
  Widget build(BuildContext context) {
    final fontSize = AppConfig.messageFontSize * AppConfig.fontSizeFactor;
    switch (event.type) {
      case EventTypes.Encrypted:
        return EncryptedContent(event: event);
      case EventTypes.Message:
      case EventTypes.Sticker:
        switch (event.messageType) {
          case MessageTypes.Image:
            final albumMembers = context.albumMembersFor(event);
            if (albumMembers != null) {
              return _buildAlbum(context, albumMembers);
            }
            if (event.isCaptionModeOrReply()) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.center,
                    child: MessageImageBuilder(
                      event: event,
                      onTapPreview: onTapPreview,
                      onTapSelectMode: onTapSelectMode,
                      maxWidth: textWidth ?? 0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (event.isBodyDiffersFromFilename())
                    SizedBox(
                      width: MessageStyle.messageBubbleWidthMediaCaption(
                        event: event,
                        context: context,
                        textWidth: textWidth,
                      ),
                      child: TwakeLinkPreview(
                        key: ValueKey('TwakeLinkPreview%${event.eventId}%'),
                        event: event,
                        localizedBody: event.body,
                        ownMessage: ownMessage,
                        fontSize: fontSize,
                        linkStyle: MessageContentStyle.linkStyleMessageContent(
                          context,
                        ),
                        richTextStyle: event.getMessageTextStyle(context),
                        canTapTaskCards: !_isSelecting,
                      ),
                    ),
                ],
              );
            }
            return OptionalSelectionContainerDisabled(
              isEnabled: PlatformInfos.isDesktop,
              child: MessageImageBuilder(
                event: event,
                onTapPreview: onTapPreview,
                onTapSelectMode: onTapSelectMode,
              ),
            );
          case MessageTypes.Sticker:
            if (event.redacted) continue textmessage;
            return OptionalSelectionContainerDisabled(
              isEnabled: PlatformInfos.isDesktop,
              child: Sticker(event),
            );
          case CuteEventContent.eventType:
            return CuteContent(event);
          case MessageTypes.Audio:
            final caption = event.isBodyDiffersFromFilename()
                ? TwakeLinkPreview(
                    key: ValueKey('TwakeLinkPreview%${event.eventId}%'),
                    event: event,
                    localizedBody: event.body,
                    ownMessage: ownMessage,
                    fontSize: fontSize,
                    linkStyle: MessageContentStyle.linkStyleMessageContent(
                      context,
                    ),
                    richTextStyle: event.getMessageTextStyle(context),
                    canTapTaskCards: !_isSelecting,
                  )
                : null;
            if ((PlatformInfos.isMobile || PlatformInfos.isMacOS
                // Disabled until https://github.com/bleonard252/just_audio_mpv/issues/3
                // is fixed
                //   || PlatformInfos.isLinux
                ) &&
                event.playsInBubble) {
              return OptionalSelectionContainerDisabled(
                isEnabled: PlatformInfos.isDesktop,
                child: AudioPlayerWidget(
                  event,
                  color: textColor,
                  timeline: timeline,
                  threadRootId: inThread
                      ? event.threadRootId ?? event.eventId
                      : null,
                  caption: caption,
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                OptionalSelectionContainerDisabled(
                  isEnabled: PlatformInfos.isDesktop,
                  child: MessageDownloadContent(
                    event,
                    canTapTaskCards: !_isSelecting,
                  ),
                ),
                if (caption != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: caption,
                  ),
                Padding(
                  padding: MessageContentStyle.endOfBubbleWidgetPadding,
                  child: OptionalSelectionContainerDisabled(
                    isEnabled: PlatformInfos.isDesktop,
                    child: Text.rich(WidgetSpan(child: endOfBubbleWidget)),
                  ),
                ),
              ],
            );

          case MessageTypes.Video:
            if (event.isCaptionModeOrReply()) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (event.isVideoAvailable) ...[
                    OptionalSelectionContainerDisabled(
                      isEnabled: PlatformInfos.isDesktop,
                      child: Align(
                        alignment: Alignment.center,
                        child: _MessageVideoBuilder(
                          event: event,
                          onFileTapped: (event) =>
                              onFileTapped(context: context, event: event),
                          textWidth: textWidth,
                        ),
                      ),
                    ),
                  ] else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Align(
                          alignment: Alignment.center,
                          child: MessageDownloadContent(
                            event,
                            canTapTaskCards: !_isSelecting,
                          ),
                        ),
                        Padding(
                          padding: MessageContentStyle.endOfBubbleWidgetPadding,
                          child: OptionalSelectionContainerDisabled(
                            isEnabled: PlatformInfos.isDesktop,
                            child: Text.rich(
                              WidgetSpan(child: endOfBubbleWidget),
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  if (event.isBodyDiffersFromFilename())
                    SizedBox(
                      width: MessageStyle.messageBubbleWidthVideoCaption(
                        event: event,
                        context: context,
                        textWidth: textWidth,
                      ),
                      child: TwakeLinkPreview(
                        key: ValueKey('TwakeLinkPreview%${event.eventId}%'),
                        event: event,
                        localizedBody: event.body,
                        ownMessage: ownMessage,
                        fontSize: fontSize,
                        linkStyle: MessageContentStyle.linkStyleMessageContent(
                          context,
                        ),
                        richTextStyle: event.getMessageTextStyle(context),
                        canTapTaskCards: !_isSelecting,
                      ),
                    ),
                ],
              );
            }
            if (event.isVideoAvailable) {
              return OptionalSelectionContainerDisabled(
                isEnabled: PlatformInfos.isDesktop,
                child: _MessageVideoBuilder(
                  event: event,
                  onFileTapped: (event) =>
                      onFileTapped(context: context, event: event),
                ),
              );
            } else {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MessageDownloadContent(event, canTapTaskCards: !_isSelecting),
                  Padding(
                    padding: MessageContentStyle.endOfBubbleWidgetPadding,
                    child: OptionalSelectionContainerDisabled(
                      isEnabled: PlatformInfos.isDesktop,
                      child: Text.rich(WidgetSpan(child: endOfBubbleWidget)),
                    ),
                  ),
                ],
              );
            }

          case MessageTypes.File:
            return Column(
              crossAxisAlignment: event.isCaptionModeOrReply()
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (event.isSending() || event.status == EventStatus.error) ...[
                  MessageUploadingContent(
                    event: event,
                    style: const MessageFileTileStyle(),
                    canTapTaskCards: !_isSelecting,
                  ),
                ] else
                  MessageDownloadContent(event, canTapTaskCards: !_isSelecting),
                if (!event.isCaptionModeOrReply())
                  Padding(
                    padding: MessageContentStyle.endOfBubbleWidgetPadding,
                    child: OptionalSelectionContainerDisabled(
                      isEnabled: PlatformInfos.isDesktop,
                      child: Text.rich(WidgetSpan(child: endOfBubbleWidget)),
                    ),
                  ),
              ],
            );

          case MessageTypes.Text:
          case MessageTypes.Notice:
          case MessageTypes.Emote:
            if (event.isCallThreadRoot) {
              return Text(
                event.callThreadRootText(L10n.of(context)!),
                style: event.getMessageTextStyle(context),
              );
            }
            if (event.meeting case final meeting?) {
              return AbsorbPointer(
                absorbing: _isSelecting,
                child: MeetingContent(
                  meeting: meeting,
                  meetBaseUrl: videoCallBaseUrl,
                ),
              );
            }
            final videoCallUrl = VideoCallHelper.extractUrl(
              event,
              videoCallBaseUrl,
            );
            if (videoCallUrl != null) {
              return VideoCallContent(callUrl: videoCallUrl);
            }
            final containedLink = event.text.getFirstValidUrl() ?? '';
            if (AppConfig.renderHtml &&
                !event.redacted &&
                event.isRichMessage &&
                containedLink.isEmpty) {
              return FormattedTextWidget(
                event: event,
                linkStyle: MessageContentStyle.linkStyleMessageContent(context),
                fontSize: fontSize,
              );
            }
            // else we fall through to the normal message rendering
            continue textmessage;
          case MessageTypes.BadEncrypted:
          case EventTypes.Encrypted:
            return EncryptedContent(event: event);
          case MessageTypes.Location:
            final geoUri = Uri.tryParse(
              event.content.tryGet<String>('geo_uri')!,
            );
            if (geoUri != null && geoUri.scheme == 'geo') {
              final latlong = geoUri.path
                  .split(';')
                  .first
                  .split(',')
                  .map((s) => double.tryParse(s))
                  .toList();
              if (latlong.length == 2 &&
                  latlong.first != null &&
                  latlong.last != null) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MapBubble(
                      latitude: latlong.first!,
                      longitude: latlong.last!,
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      icon: Icon(Icons.location_on_outlined, color: textColor),
                      onPressed: UrlLauncher(
                        context,
                        url: geoUri.toString(),
                      ).launchUrl,
                      label: Text(
                        L10n.of(context)!.openInMaps,
                        style: TextStyle(color: textColor),
                      ),
                    ),
                  ],
                );
              }
            }
            continue textmessage;
          case MessageTypes.None:
          textmessage:
          default:
            return FutureBuilder<String>(
              future: event.calcLocalizedBody(
                MatrixLocals(L10n.of(context)!),
                hideReply: true,
              ),
              builder: (context, snapshot) {
                final localizedBody =
                    snapshot.data ??
                    event.calcLocalizedBodyFallback(
                      MatrixLocals(L10n.of(context)!),
                      hideReply: true,
                    );
                return TwakeLinkPreview(
                  key: ValueKey('TwakeLinkPreview%${event.eventId}%'),
                  event: event,
                  localizedBody: localizedBody,
                  ownMessage: ownMessage,
                  fontSize: fontSize,
                  linkStyle: MessageContentStyle.linkStyleMessageContent(
                    context,
                  ),
                  richTextStyle: event.getMessageTextStyle(context),
                  canTapTaskCards: !_isSelecting,
                );
              },
            );
        }
      case final type when PollEventTypes.starts.contains(type):
        return PollContent(
          pollRef: PollRef(roomId: event.room.id, pollEventId: event.eventId),
          sendState: pollSendStateOf(event.status),
          textColor: textColor,
          endOfBubbleWidget: endOfBubbleWidget,
          removedNotice: _removedNotice(context),
          onSelectMessage: _selectInsteadOfVote,
        );
      default:
        return OptionalSelectionContainerDisabled(
          isEnabled: PlatformInfos.isDesktop,
          child: UnknownContent(event: event),
        );
    }
  }
}

class _MessageVideoBuilder extends StatelessWidget {
  final Event event;
  final double? textWidth;

  final void Function(Event event) onFileTapped;

  const _MessageVideoBuilder({
    required this.event,
    required this.onFileTapped,
    this.textWidth,
  });

  @override
  Widget build(BuildContext context) {
    DisplayImageInfo? displayImageInfo =
        event.getOriginalResolution()?.getDisplayImageInfo(context) ??
        Size(
          MessageContentStyle.imageWidth(context),
          MessageContentStyle.imageHeight(context),
        ).getDisplayImageInfo(context);

    if (isSendingVideo()) {
      displayImageInfo = Size(
        MessageContentStyle.imageWidth(context),
        MessageContentStyle.imageHeight(context),
      ).getDisplayImageInfo(context);
      return SendingVideoWidget(
        key: ValueKey(event.eventId),
        event: event,
        displayImageInfo: displayImageInfo,
        bubbleWidth: textWidth,
      );
    }

    if (event.status == EventStatus.error) {
      return MessageVideoUploadContent(
        event: event,
        width: displayImageInfo.size.width,
        height: displayImageInfo.size.height,
        bubbleWidth: textWidth,
      );
    }

    return DriveSaveProgress(
      attachment: event.driveAttachment,
      child: MessageVideoDownloadContent(
        event: event,
        width: displayImageInfo.size.width,
        height: displayImageInfo.size.height,
        bubbleWidth: textWidth,
      ),
    );
  }

  bool isSendingVideo() {
    return event.isSending() && event.messageType == MessageTypes.Video;
  }
}
