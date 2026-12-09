import 'dart:math';

import 'package:twake_chat/pages/chat/events/message/display_name_widget.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';
import 'package:twake_chat/pages/chat/events/message_time_style.dart';
import 'package:twake_chat/presentation/model/chat/events/message/message_metrics.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:matrix/matrix.dart';

mixin MessageContentBuilderMixin {
  MessageMetrics? getSizeMessageBubbleWidth(
    BuildContext context, {
    required Event event,
    required double maxWidth,
    bool hideDisplayName = false,
    bool isEdited = false,
    Timeline? timeline,
  }) {
    final isNotSupportCalcSize =
        {
          MessageTypes.File,
          MessageTypes.Image,
          MessageTypes.Video,
          MessageTypes.Audio,
        }.contains(event.messageType) &&
        !event.isCaptionModeOrReply();

    if (isNotSupportCalcSize) {
      return null;
    }

    if (event.text.isEmpty && !event.redacted) {
      return null;
    }

    final sizeWidthDisplayName = _paintDisplayName(
      context,
      event,
      maxWidth,
    ).width;

    final messageMetrics = _getMessageMetrics(
      context,
      event,
      maxWidth,
      isEdited: isEdited && !event.redacted,
      timeline: timeline,
    );

    if (hideDisplayName) {
      return messageMetrics;
    }

    const rightSpaceDisplayName = 16.0;

    final totalDisplayNameWidth = sizeWidthDisplayName + rightSpaceDisplayName;

    final totalWidth = min<double>(
      maxWidth,
      max<double>(totalDisplayNameWidth, messageMetrics.totalMessageWidth),
    );

    return MessageMetrics(
      totalMessageWidth: totalWidth,
      isNeedAddNewLine: messageMetrics.isNeedAddNewLine,
    );
  }

  TextPainter _paintDisplayName(
    BuildContext context,
    Event event,
    double maxWidth,
  ) {
    return TextPainter(
      textScaler: MediaQuery.textScalerOf(context),
      text: TextSpan(
        text: event.isCaptionModeOrReply()
            ? event.bodyWithoutReplyFallback
            : event.senderFromMemoryOrFallback
                  .calcDisplayname()
                  .shortenDisplayName(
                    maxCharacters:
                        DisplayNameWidget.maxCharactersDisplayNameBubble,
                  ),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      maxLines: 2,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: 0, maxWidth: maxWidth);
  }

  TextPainter _paintMessageText(
    BuildContext context,
    Event event,
    double maxWidth, {
    Timeline? timeline,
  }) {
    // Use the display event (latest edit) so text content and style both
    // match what MessageContent actually renders.
    final displayEvent = timeline != null
        ? event.getDisplayEventWithoutEditEvent(timeline)
        : event;
    return TextPainter(
      textScaler: MediaQuery.textScalerOf(context),
      text: TextSpan(
        text: displayEvent.isCaptionModeOrReply()
            ? displayEvent.bodyWithoutReplyFallback
            : displayEvent.calcLocalizedBodyFallback(
                MatrixLocals(L10n.of(context)!),
                hideReply: true,
                plaintextBody: true,
              ),
        style: displayEvent.getMessageTextStyle(context),
      ),
      textDirection: TextDirection.ltr,
    )..layout(minWidth: 0, maxWidth: maxWidth);
  }

  double _getWidthMessageTime(
    BuildContext context,
    Event event,
    double maxWidth,
  ) {
    final painTimeText = TextPainter(
      textScaler: MediaQuery.textScalerOf(context),
      text: TextSpan(
        text: DateFormat("HH:mm").format(event.originServerTs),
        style: Theme.of(context).textTheme.bodySmall?.merge(
          TextStyle(
            color: event.timelineOverlayMessage
                ? MessageContentStyle.onMediaColor
                : Theme.of(context).colorScheme.onSurfaceVariant,
            letterSpacing: 0.4,
          ),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(minWidth: 0, maxWidth: maxWidth);

    const pushpinIconSize = MessageStyle.pushpinIconSize;
    const paddingAllPushpin = MessageStyle.paddingAllPushpin;
    const paddingToTimeSpacing = 4.0;
    const seenByRowIconSize = MessageTimeStyle.seenByRowIconSize;
    final paddingTimeAndIcon = MessageTimeStyle.paddingTimeAndIcon;

    double totalWidth = painTimeText.width;

    if (event.isPinned) {
      totalWidth +=
          paddingTimeAndIcon +
          pushpinIconSize +
          paddingAllPushpin +
          paddingToTimeSpacing;
    }

    if (event.isOwnMessage) {
      totalWidth += paddingTimeAndIcon + seenByRowIconSize;
    }

    return totalWidth;
  }

  MessageMetrics _getMessageMetrics(
    BuildContext context,
    Event event,
    double maxWidth, {
    bool isEdited = false,
    Timeline? timeline,
  }) {
    const spaceMessageAndTime = 8.0;
    final spaceHasEdited = isEdited ? 56.0 : 0.0;
    final spaceHasPinned = event.isPinned ? MessageStyle.pushpinIconSize : 0.0;

    final paintedMessageText = _paintMessageText(
      context,
      event,
      maxWidth,
      timeline: timeline,
    );
    final sizeMessageTime = _getWidthMessageTime(context, event, maxWidth);
    final messageTimeAndPaddingWidth =
        sizeMessageTime + spaceMessageAndTime + spaceHasEdited + spaceHasPinned;
    final messageTextWidth = paintedMessageText.width;

    // A caption that already fills the available width must not shrink to the
    // width of its final line. The media uses this metric as its target width.
    if (event.isCaptionModeOrReply() && messageTextWidth >= maxWidth) {
      return MessageMetrics(
        totalMessageWidth: maxWidth,
        isNeedAddNewLine: true,
      );
    }

    final TextRange lastLineRange = paintedMessageText.getLineBoundary(
      paintedMessageText.getPositionForOffset(
        Offset(paintedMessageText.size.width, paintedMessageText.size.height),
      ),
    );

    // Validate that the text range is not empty to avoid invalid selection
    if (lastLineRange.start == lastLineRange.end) {
      // When text range is empty (malformed message), ensure minimum bubble width
      // Use at least the width needed for timestamp + padding
      final minContentWidth = messageTimeAndPaddingWidth;
      final contentWidth = max(messageTextWidth, minContentWidth);

      final totalMessageWidth = contentWidth < maxWidth
          ? contentWidth
          : maxWidth;

      return MessageMetrics(
        totalMessageWidth: totalMessageWidth,
        isNeedAddNewLine: true,
      );
    }

    final List<TextBox> lastLineBoxes = paintedMessageText.getBoxesForSelection(
      TextSelection(
        baseOffset: lastLineRange.start,
        extentOffset: lastLineRange.end,
      ),
    );
    final lastLineWidth = lastLineBoxes.last.right;

    double totalMessageWidth = messageTextWidth;
    bool isNeedAddNewLine;

    if (lastLineWidth < messageTextWidth &&
        messageTextWidth - lastLineWidth >= messageTimeAndPaddingWidth &&
        messageTextWidth < maxWidth) {
      totalMessageWidth = messageTextWidth;
      isNeedAddNewLine =
          event.isCaptionModeOrReply() ||
          (event.status == EventStatus.error &&
              event.messageType == MessageTypes.Text);
    } else {
      totalMessageWidth = _calculateTotalMessageWidth(
        lastLineWidth,
        messageTimeAndPaddingWidth,
        maxWidth,
      );

      isNeedAddNewLine = _checkNeedAddNewLine(
        totalMessageWidth,
        maxWidth,
        isEdited: isEdited,
        event: event,
      );
    }

    final metrics = MessageMetrics(
      totalMessageWidth: totalMessageWidth,
      isNeedAddNewLine: isNeedAddNewLine,
    );

    return metrics;
  }

  double _calculateTotalMessageWidth(
    double lastLineWidth,
    double messageTimeAndPaddingWidth,
    double maxWidth,
  ) {
    final lastLineWithTimeWidth = lastLineWidth + messageTimeAndPaddingWidth;

    if (lastLineWithTimeWidth < maxWidth) {
      return lastLineWithTimeWidth;
    } else {
      return maxWidth;
    }
  }

  bool _checkNeedAddNewLine(
    double totalMessageWidth,
    double maxWidth, {
    bool isEdited = false,
    required Event event,
  }) {
    if (event.isCaptionModeOrReply()) {
      return true;
    }
    if (event.status == EventStatus.error &&
        event.messageType == MessageTypes.Text) {
      return true;
    }
    if (event.body.getFirstValidUrl() != null) {
      return true;
    }
    if (totalMessageWidth == maxWidth) {
      return true;
    } else {
      if (isEdited) {
        // If the message is edited, we need to add a new line
        // to avoid the text being cut off.
        return true;
      } else {
        // If the message is not edited, we can fit it in one line.
        return false;
      }
    }
  }

  bool isContainsTagName(Event event) {
    const matrixToScheme = "https://matrix.to/#/";
    const matrixScheme = "matrix:";

    final formattedText = event.formattedText;

    if (formattedText.isEmpty || !formattedText.isContainsATag()) {
      return false;
    }

    final List<String> listHrefs = formattedText.extractAllHrefs();

    for (final href in listHrefs) {
      final hrefLower = href.toLowerCase();

      if (!hrefLower.startsWith(matrixToScheme) &&
          !hrefLower.startsWith(matrixScheme)) {
        continue;
      }

      var isPill = true;

      if (hrefLower.startsWith(matrixToScheme)) {
        isPill = _handleMatrixToSchemeTagName(href, matrixToScheme);
      } else {
        isPill = _handleMatrixSchemeTagName(hrefLower);
      }

      if (isPill) {
        return true;
      }
    }

    return false;
  }

  bool _handleMatrixToSchemeTagName(String href, String matrixToScheme) {
    final urlPart = href.substring(matrixToScheme.length).split('?').first;
    var identifier = '';
    try {
      identifier = Uri.decodeComponent(urlPart);
    } catch (_) {
      identifier = urlPart;
    }
    return RegExp(r'^[@#!+][^:]+:[^\/]+$').firstMatch(identifier) != null;
  }

  bool _handleMatrixSchemeTagName(String hrefLower) {
    final match = RegExp(
      r'^matrix:(r|roomid|u)\/([^\/]+)$',
    ).firstMatch(hrefLower.split('?').first.split('#').first);
    if (match == null || match.group(2) == null) {
      return false;
    }

    final sigil = {'r': '#', 'roomid': '!', 'u': '@'}[match.group(1)];

    return sigil != null;
  }

  bool isContainsSpecialHTMLTag(Event event) {
    final formattedText = event.formattedText;
    final specialTags = [
      'b',
      'strong',
      'tt',
      'h[1-6]',
      'code',
      'pre',
      'blockquote',
      'i',
      'em',
    ];
    final specialTagsPattern = specialTags.join('|');
    final specialTagRegex = RegExp(
      '<($specialTagsPattern)[^>]{0,500}>.*?</($specialTagsPattern)>|<hr[^>]{0,500}>',
      multiLine: true,
      dotAll: true,
    );
    return specialTagRegex.hasMatch(formattedText);
  }
}
