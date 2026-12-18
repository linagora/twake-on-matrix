import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:file_saver/file_saver.dart';
import 'package:twake_chat/utils/search/steps/diacritic_strip_step.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';
import 'package:crypto/crypto.dart';

extension StringCasingExtension on String {
  @Deprecated('Use DiacriticStripStep from TextSearch')
  String removeDiacritics() {
    const withDia =
        'ÀÁÂÃÄÅàáâãäåÒÓÔÕÕÖØòóôõöøÈÉÊËèéêëðÇçÐÌÍÎÏìíîïÙÚÛÜùúûüÑñŠšŸÿýŽž';
    const withoutDia =
        'AAAAAAaaaaaaOOOOOOOooooooEEEEeeeeeCcDIIIIiiiiUUUUuuuuNnSsYyyZz';

    String str = this;
    for (int i = 0; i < withDia.length; i++) {
      str = str.replaceAll(withDia[i], withoutDia[i]);
    }

    return str;
  }

  String getShortcutNameForAvatar() {
    final words = trim().split(RegExp('\\s+'));

    if (words.isEmpty || words[0] == '') {
      return '@';
    }

    final first = words[0];
    final last = words.length > 1 ? words[1] : '';
    final codeUnits = StringBuffer();

    if (first.isNotEmpty) {
      codeUnits.writeCharCode(first.runes.first);
    }

    if (last.isNotEmpty) {
      codeUnits.writeCharCode(last.runes.first);
    }

    return codeUnits.toString().toUpperCase();
  }

  String capitalize(BuildContext context) {
    return toBeginningOfSentenceCase(this, L10n.of(context)!.localeName) ??
        this;
  }

  bool isCurrentMatrixId(BuildContext context) {
    if (isEmpty) {
      return false;
    }
    return Matrix.of(context).client.userID == this;
  }

  String? getFirstValidUrl() {
    final RegExp regex = RegExp(
      r'https:\/\/[^\s]{1,2048}',
      caseSensitive: false,
    );
    final List<String?> matches = regex
        .allMatches(this)
        .map((m) => m.group(0))
        .toList();

    if (matches.isEmpty) {
      return null;
    }

    final String? firstValidLink = matches.firstWhereOrNull((link) {
      if (link == null) return false;
      return Uri.tryParse(link)?.isAbsolute ?? false;
    });
    return firstValidLink;
  }

  // Removes markdowned links from a string based on the unformatted text
  // Workaround for content['formatted_body'] which formats urls in a way that makes them unusable
  String unMarkdownLinks(String unformattedText) {
    final RegExp regex = RegExp(r'https:\/\/[^\s]{1,2048}');

    final Iterable<Match> formattedLinksMatches = regex.allMatches(this);
    final Iterable<Match> unformattedLinksMatches = regex.allMatches(
      unformattedText,
    );

    if (formattedLinksMatches.isEmpty ||
        unformattedLinksMatches.isEmpty ||
        formattedLinksMatches.length != unformattedLinksMatches.length) {
      return this;
    }

    var unMarkdownedText = this;

    final Iterator<Match> formattedIterator = formattedLinksMatches.iterator;
    final Iterator<Match> unformattedIterator =
        unformattedLinksMatches.iterator;

    // Replace respectively all formatted links with unformatted links
    while (formattedIterator.moveNext() && unformattedIterator.moveNext()) {
      final Match formattedLinkMatch = formattedIterator.current;
      final Match unformattedLinkMatch = unformattedIterator.current;

      final String formattedLink = formattedLinkMatch.group(0)!;
      final String unformattedLink = unformattedLinkMatch.group(0)!;

      unMarkdownedText = unMarkdownedText.replaceFirst(
        formattedLink,
        unformattedLink,
      );
    }

    return unMarkdownedText;
  }

  bool isEventIdOlderOrSameAs(Timeline timeline, String thatEventId) {
    if (timeline.events.isEmpty) return false;

    final firstEvent = timeline.events.firstWhereOrNull(
      (e) => e.eventId == this,
    );
    final secondEvent = timeline.events.firstWhereOrNull(
      (e) => e.eventId == thatEventId,
    );

    if (secondEvent == null || firstEvent == null) return false;

    return this == thatEventId ||
        timeline.events.indexOf(secondEvent) >
            timeline.events.indexOf(firstEvent);
  }

  MimeType toMimeTypeEnum() {
    switch (this) {
      case 'image/jpeg':
        return MimeType.jpeg;
      case 'image/png':
        return MimeType.png;
      case 'image/gif':
        return MimeType.gif;
      case 'image/bmp':
        return MimeType.bmp;
      case 'video/mpeg':
        return MimeType.mpeg;
      case 'video/x-msvideo':
        return MimeType.avi;
      case 'audio/mpeg':
        return MimeType.mp3;
      case 'audio/aac':
        return MimeType.aac;
      case 'application/pdf':
        return MimeType.pdf;
      case 'application/epub+zip':
        return MimeType.epub;
      case 'application/json':
        return MimeType.json;
      case 'font/otf':
        return MimeType.otf;
      case 'font/ttf':
        return MimeType.ttf;
      case 'application/zip':
        return MimeType.zip;
      case 'application/vnd.oasis.opendocument.presentation':
        return MimeType.openDocPresentation;
      case 'application/vnd.oasis.opendocument.text':
        return MimeType.openDocText;
      case 'application/vnd.oasis.opendocument.spreadsheet':
        return MimeType.openDocSheets;
      case 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet':
        return MimeType.microsoftExcel;
      case 'application/vnd.openxmlformats-officedocument.presentationml.presentation':
        return MimeType.microsoftPresentation;
      case 'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
        return MimeType.microsoftWord;
      case 'application/vnd.etsi.asic-e+zip':
        return MimeType.asice;
      case 'application/vnd.etsi.asic-s+zip':
        return MimeType.asics;
      case 'application/octet-stream':
        return MimeType.other;
      case 'text/plain':
        return MimeType.text;
      case 'text/csv':
        return MimeType.csv;
      default:
        return MimeType.other;
    }
  }

  bool containsWord(String word) {
    final containsWordRegex = RegExp("\\b(?:$word)\\b", caseSensitive: false);
    return containsWordRegex.hasMatch(this);
  }

  String htmlHighlightText(targetText) {
    final outsideHtmlTagRegex = RegExp(
      '(<[^>]*>)|(${RegExp.escape(targetText)})',
      caseSensitive: false,
    );

    final highlightedContent = replaceAllMapped(outsideHtmlTagRegex, (match) {
      if (match.group(1) != null) {
        return match.group(1)!;
      } else {
        return '<span data-mx-bg-color=gold>${match.group(2)}</span>';
      }
    });

    return highlightedContent;
  }

  List<TextSpan> buildHighlightTextSpans(
    String highlightText, {
    TextStyle? style,
    TextStyle? highlightStyle,
    GestureRecognizer? recognizer,
  }) {
    if (highlightText.isEmpty || isEmpty) {
      return [TextSpan(text: this, style: style, recognizer: recognizer)];
    }

    final ranges = _diacriticInsensitiveMatchRanges(highlightText);
    final List<TextSpan> spans = [];
    var cursor = 0;
    for (final range in ranges) {
      spans.add(
        TextSpan(
          text: substring(cursor, range.start),
          style: style,
          recognizer: recognizer,
        ),
      );
      spans.add(
        TextSpan(
          text: substring(range.start, range.end),
          style: highlightStyle,
          recognizer: recognizer,
        ),
      );
      cursor = range.end;
    }
    spans.add(
      TextSpan(text: substring(cursor), style: style, recognizer: recognizer),
    );
    return spans;
  }

  static const _highlightNormalizer = DiacriticStripStep();

  static String _normalizeForHighlight(String input) =>
      _highlightNormalizer.normalize(input).toLowerCase();

  List<({int start, int end})> _diacriticInsensitiveMatchRanges(
    String keyword,
  ) {
    final needle = _normalizeForHighlight(keyword);
    if (needle.isEmpty) return const [];

    final normalized = StringBuffer();
    final starts = <int>[];
    final ends = <int>[];
    var offset = 0;
    for (final rune in runes) {
      final char = String.fromCharCode(rune);
      final piece = _normalizeForHighlight(char);
      if (piece.isEmpty && ends.isNotEmpty) {
        ends[ends.length - 1] = offset + char.length;
      }
      for (var i = 0; i < piece.length; i++) {
        starts.add(offset);
        ends.add(offset + char.length);
      }
      normalized.write(piece);
      offset += char.length;
    }

    final ranges = <({int start, int end})>[];
    for (final match in needle.allMatches(normalized.toString())) {
      ranges.add((start: starts[match.start], end: ends[match.end - 1]));
    }
    return ranges;
  }

  List<T> splitMapJoinToList<T>(
    Pattern pattern, {
    required T Function(Match) onMatch,
    required T Function(String) onNonMatch,
  }) {
    final List<T> result = [];
    splitMapJoin(
      pattern,
      onMatch: (Match match) {
        result.add(onMatch(match));
        return '';
      },
      onNonMatch: (String nonMatch) {
        result.add(onNonMatch(nonMatch));
        return '';
      },
    );
    return result;
  }

  String shortenDisplayName({required int maxCharacters}) {
    if (length < maxCharacters) return this;
    return substring(0, maxCharacters);
  }

  String substringToHighlight(String highlightText, {int prefixLength = 0}) {
    if (prefixLength < 0) return this;
    final index =
        _diacriticInsensitiveMatchRanges(highlightText).firstOrNull?.start ??
        -1;
    if (index > prefixLength) {
      final enterIndex = substring(
        index - prefixLength,
        index,
      ).lastIndexOf(RegExp(r'\n'));
      if (enterIndex <= -1) {
        return '...${substring(index - prefixLength)}';
      }
      return '...${substring(index - prefixLength + enterIndex + 1)}';
    }
    if (index <= -1) {
      return this;
    }
    final enterIndex = substring(0, index).lastIndexOf(RegExp(r'\n'));
    if (enterIndex <= -1) {
      return this;
    }
    return '...${substring(enterIndex + 1)}';
  }

  String msisdnSanitizer() {
    var msisdn = trim();
    msisdn = msisdn.replaceAll("+", "");
    msisdn = msisdn.replaceAll(RegExp(r'[^0-9]'), '');
    return msisdn;
  }

  /// Ref: https://spec.matrix.org/v1.6/rooms/v4/#event-ids
  String get urlSafeBase64 {
    return replaceAll('+', '-').replaceAll('/', '_');
  }

  /// Counts nesting so a nested `<mx-reply>` cannot leave the outer
  /// block's tail visible.
  String removeReplyFallback() {
    final result = StringBuffer();
    var copiedUpTo = 0;
    var depth = 0;
    var blockStart = 0;
    var lastCloseEnd = -1;
    for (final tag in RegExp(
      '</?mx-reply>',
      caseSensitive: false,
    ).allMatches(this)) {
      final isClosing = tag[0]![1] == '/';
      if (!isClosing) {
        if (depth == 0) blockStart = tag.start;
        depth++;
      } else if (depth > 0) {
        depth--;
        lastCloseEnd = tag.end;
        if (depth == 0) {
          result.write(substring(copiedUpTo, blockStart));
          copiedUpTo = tag.end;
        }
      }
    }
    if (depth > 0 && lastCloseEnd > blockStart) {
      result.write(substring(copiedUpTo, blockStart));
      copiedUpTo = lastCloseEnd;
    }
    result.write(substring(copiedUpTo));
    return result.toString();
  }

  String get sha256Hash {
    return sha256.convert(utf8.encode(this)).toString();
  }

  String normalizePhoneNumber() {
    return replaceAll(RegExp(r'\D'), '');
  }

  String normalizePhoneNumberToInvite() {
    return replaceAll(RegExp(r'[^\d+]'), '');
  }

  bool isContainsUrlSeparator() {
    final separatorRegExp = RegExp(r'://');
    return separatorRegExp.hasMatch(this);
  }

  String removeUrlSeparatorAndPreceding() {
    final separatorRegExp = RegExp(r'\b[^ ]{0,100}://');
    final standAloneSeparatorRegExp = RegExp(r' {0,10}:// {0,10}');

    return replaceAll(
      separatorRegExp,
      '',
    ).replaceAll(standAloneSeparatorRegExp, ' ');
  }

  bool isContainsATag() {
    final aTagRegex = RegExp(r'<a[^>]{0,500}>([^<]{1,1000})</a>');
    return aTagRegex.hasMatch(this);
  }

  List<String> extractAllHrefs() {
    final regex = RegExp(
      r'<a[^>]{0,500}href="([^"]{0,2048})"[^>]{0,500}>[^<]{0,1000}</a>',
    );
    final matches = regex.allMatches(this);
    return matches.map((match) => match.group(1)!).toList();
  }

  String? extractInnerText() {
    final regex = RegExp(r'<a[^>]{0,500}>([^<]{0,1000})</a>');
    final match = regex.firstMatch(this);
    return match?.group(1);
  }

  String? findContactIdByHash({
    required Map<String, List<String>> hashToContactIdMappings,
  }) {
    for (final entry in hashToContactIdMappings.entries) {
      if (entry.value.contains(this)) {
        return entry.key;
      }
    }
    return null;
  }

  bool isPhoneNumberFormatted() {
    return RegExp(r'^\+?$|^\+?\d+$').hasMatch(replaceAll(' ', ''));
  }

  String get msgTypeFromMime {
    final mime = trim().toLowerCase();
    if (mime.startsWith('image/')) {
      return MessageTypes.Image;
    }
    if (mime.startsWith('video/')) {
      return MessageTypes.Video;
    }
    if (mime.startsWith('audio/')) {
      return MessageTypes.Audio;
    }
    return MessageTypes.File;
  }
}
