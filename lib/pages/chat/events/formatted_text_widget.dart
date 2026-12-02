import 'dart:convert';
import 'dart:math';

import 'package:twake_chat/pages/chat/events/html_message.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/markdown_fix.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart' hide Visibility;

class FormattedTextWidget extends StatelessWidget {
  final Event event;
  final double fontSize;
  final TextStyle? linkStyle;

  const FormattedTextWidget({
    super.key,
    required this.event,
    required this.fontSize,
    this.linkStyle,
  });

  @override
  Widget build(BuildContext context) {
    var html = event.formattedText.isNotEmpty
        ? fixDoubleEncodedAutolinks(
            fixDoubleEncodedCodeBlocks(event.formattedText),
            source: event.body,
          )
        : const HtmlEscape(HtmlEscapeMode.element)
              .convert(event.calcUnlocalizedBody(hideReply: true))
              .replaceAll('\n', '<br/>');
    if (event.isRoomMention) {
      html = _highlightRoomMentions(
        html,
        Theme.of(context).colorScheme.primary,
      );
    }

    if (event.messageType == MessageTypes.Emote) {
      html = '* $html';
    }
    final bigEmotes =
        event.onlyEmotes && event.numberEmotes > 0 && event.numberEmotes <= 10;

    return HtmlMessage(
      html: html,
      defaultTextStyle: event.getMessageTextStyle(context),
      linkStyle: linkStyle,
      room: event.room,
      emoteSize: bigEmotes ? fontSize * 3 : fontSize * 1.5,
    );
  }
}

final _htmlTag = RegExp(
  r'''<(/?)(\w{0,10})(?:[^>"']|"[^"]{0,500}"|'[^']{0,500}'){0,500}>''',
);

// Only in text, never inside a tag or a code block.
String _highlightRoomMentions(String html, Color color) {
  final hex = (color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  var codeDepth = 0;
  return html.splitMapJoin(
    _htmlTag,
    onMatch: (tag) {
      final name = tag[2]!.toLowerCase();
      if (name == 'code' || name == 'pre') {
        codeDepth = max(0, codeDepth + (tag[1]!.isEmpty ? 1 : -1));
      }
      return tag[0]!;
    },
    onNonMatch: (text) => codeDepth > 0
        ? text
        : text.replaceAll(
            roomMentionPattern,
            '<span data-mx-color="#$hex">@room</span>',
          ),
  );
}
