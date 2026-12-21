import 'package:twake_chat/domain/tasks/policy/task_link_policy.dart';
import 'package:twake_chat/pages/chat/events/formatted_text_widget.dart';
import 'package:twake_chat/pages/tasks/widgets/task_cards.dart';
import 'package:twake_chat/presentation/mixins/linkify_mixin.dart';
import 'package:twake_chat/presentation/widget_keys/link_preview_keys.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview_item.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_view.dart';
import 'package:flutter/material.dart';
import 'package:linkfy_text/linkfy_text.dart';
import 'package:matrix/matrix.dart' hide Visibility;

class TwakeLinkPreview extends StatelessWidget with LinkifyMixin {
  final Event event;
  final String localizedBody;
  final bool ownMessage;
  final double fontSize;
  final TextStyle? linkStyle;
  final TextStyle? richTextStyle;
  final bool canTapTaskCards;

  const TwakeLinkPreview({
    super.key,
    required this.event,
    required this.localizedBody,
    required this.ownMessage,
    required this.fontSize,
    this.linkStyle,
    this.richTextStyle,
    this.canTapTaskCards = true,
  });

  static const _taskLinks = TaskLinkPolicy();

  static ValueKey<String> get twakeLinkViewKey =>
      LinkPreviewKeys.twakeLinkView.valueKey;

  static ValueKey<String> get twakeLinkPreviewItemKey =>
      LinkPreviewKeys.twakeLinkPreviewItem.valueKey;

  @override
  Widget build(BuildContext context) {
    // A preview would send the link to the homeserver in clear.
    final firstLink = event.room.encrypted
        ? null
        : localizedBody.getFirstValidUrl();
    final previewLink = _taskLinks.hasTaskShape(firstLink) ? null : firstLink;
    final linkTap = linkTapHandlers(context);
    final message = TwakeLinkView(
      key: twakeLinkViewKey,
      firstValidUrl: previewLink,
      body: event.formattedText.isNotEmpty || event.isRoomMention
          ? FormattedTextWidget(
              event: event,
              linkStyle: linkStyle,
              fontSize: fontSize,
            )
          : Listener(
              onPointerUp: linkTap.onPointerEnd,
              onPointerCancel: linkTap.onPointerEnd,
              child: MatrixLinkifyText(
                text: localizedBody,
                textStyle: richTextStyle,
                linkStyle: linkStyle,
                linkTypes: const [LinkType.url, LinkType.phone, LinkType.date],
                textAlign: TextAlign.start,
                onTapDownLink: linkTap.onTapDownLink,
                onTapLink: linkTap.onTapLink,
                linkBuilder: (link, style) {
                  if (link.type != LinkType.url) return null;
                  final url = link.value;
                  if (url == null) return null;
                  // Returning null would still style the span as a link.
                  return filenameLinkAsPlainText(
                    url: url,
                    childrenSpan: TextSpan(text: url),
                    linkStyle: richTextStyle,
                    textStyle: richTextStyle,
                  );
                },
              ),
            ),
      previewItemWidget: TwakeLinkPreviewItem(
        key: twakeLinkPreviewItemKey,
        ownMessage: ownMessage,
        previewLink: previewLink,
      ),
    );
    if (!_taskLinks.mentionsTask(localizedBody)) return message;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        message,
        AbsorbPointer(
          absorbing: !canTapTaskCards,
          child: TaskCards(text: localizedBody),
        ),
      ],
    );
  }
}
