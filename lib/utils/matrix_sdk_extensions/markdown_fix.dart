import 'package:html_unescape/html_unescape.dart';

final _codeContentPattern = RegExp(
  r'(<code[^>]*>)(.*?)(</code>)',
  dotAll: true,
);

final _doubleEncodedEntity = RegExp(r'&amp;(#?[a-zA-Z0-9]+;)');

// Bounded per ADR 0033: an href up to the 2048-char URL limit, anchor text
// up to 1000 chars.
final _anchorPattern = RegExp(r'<a href="([^"]{0,2048})">([^<]{0,1000})</a>');

final _percentEscape = RegExp('%[0-9A-Fa-f]{2}');

/// Fixes the `href` of bare-URL links that markdown encoded twice.
///
/// package:markdown builds the `href` of a GitHub-flavored autolink with
/// `Uri.encodeFull`, which also encodes `%`: `%3A` becomes `%253A` and the
/// link no longer opens its target. Only anchors whose `href` is exactly
/// that encoding of their text (with `http://` added for `www.` links) are
/// rewritten, keeping existing `%XX` escapes as CommonMark does for other
/// links; every other anchor is left as it is.
///
/// [source] is the markdown the HTML came from (the event `body`). An anchor
/// whose href is written there as an explicit destination (`](href`) was
/// not an autolink and is kept, even when it matches the pattern above.
String fixDoubleEncodedAutolinks(String html, {required String source}) {
  final unescape = HtmlUnescape();
  return html.replaceAllMapped(_anchorPattern, (match) {
    final href = unescape.convert(match.group(1)!);
    if (source.contains(']($href') || source.contains('](<$href')) {
      return match.group(0)!;
    }
    final text = match.group(2)!;
    final url = unescape.convert(text);
    final destination = href == Uri.encodeFull(url)
        ? url
        : href == Uri.encodeFull('http://$url')
        ? 'http://$url'
        : null;
    if (destination == null) return match.group(0)!;
    final fixedHref = destination
        .splitMapJoin(
          _percentEscape,
          onMatch: (escape) => escape.group(0)!,
          onNonMatch: Uri.encodeFull,
        )
        .replaceAll('&', '&amp;')
        .replaceAll('"', '&quot;');
    return '<a href="$fixedHref">$text</a>';
  });
}

final _fenceLine = RegExp(r'^ {0,3}(`{3,}(?=[^`]*$)|~{3,})');
final _quotePrefix = RegExp(r'^(?: {0,3}> ?)*');
final _setextUnderline = RegExp(r'^( *)(=+|-+)[ \t]*$');
final _listItem = RegExp(r'^( {0,3})([-+*]|\d{1,9}[.)])( +)(?=\S)');
final _headingOrItem = RegExp(r'^ {0,3}(#{1,6}|[-+*]|1[.)])([ \t]|$)');
final _orderedItem = RegExp(r'^ {0,3}\d{1,9}[.)]([ \t]|$)');
final _thematicBreak = RegExp(
  r'^ {0,3}((\*[ \t]*){3,}|(_[ \t]*){3,}|(-[ \t]*){3,})$',
);
final _indentedCode = RegExp(r'^( {4}|\t)');

/// Setext headings and lazy quote lines off, as the web client reads them.
String lineByLineMarkdown(String text) {
  final reader = _LineReader();
  return text.split('\n').expand(reader.read).join('\n');
}

class _LineReader {
  String? _fence;
  bool _fenceQuoted = false;
  // Whether the open paragraph is in a quote; null when none is open.
  bool? _paragraphQuoted;
  bool _afterQuote = false;
  // Content indent of the list item the open paragraph belongs to.
  int? _itemIndent;

  Iterable<String> read(String line) {
    final prefix = _quotePrefix.stringMatch(line)!;
    final endsQuote =
        prefix.isEmpty &&
        line.trim().isNotEmpty &&
        (_afterQuote || (_fence != null && _fenceQuoted));
    if (endsQuote) _paragraphQuoted = null;
    final output = _readCode(line, prefix) ? line : _readText(line, prefix);
    return endsQuote ? ['', output] : [output];
  }

  bool _readCode(String line, String prefix) {
    if (_fence != null && _fenceQuoted && prefix.isEmpty) _fence = null;
    final inCode = _fence != null;
    final body = !inCode || _fenceQuoted ? line.substring(prefix.length) : line;
    _fence = _fenceAfter(_fence, body);
    if (!inCode && _fence != null) _fenceQuoted = prefix.isNotEmpty;
    if (!inCode && _fence == null) return false;
    _paragraphQuoted = null;
    _afterQuote = false;
    return true;
  }

  String _readText(String line, String prefix) {
    final quoted = prefix.isNotEmpty;
    _afterQuote = quoted;
    final content = line.substring(prefix.length);
    final open = _paragraphQuoted == quoted;
    final indent = open ? _underlineIndent(content) : null;
    if (indent != null) {
      final start = prefix.length + indent;
      return '${line.substring(0, start)}\\${line.substring(start)}';
    }
    _readParagraph(content, quoted: quoted, open: open);
    return line;
  }

  // A paragraph of a list item is only underlined inside the item.
  int? _underlineIndent(String content) {
    final indent = _setextUnderline.firstMatch(content)?[1]!.length;
    final base = _itemIndent ?? 0;
    if (indent == null || indent < base || indent - base > 3) return null;
    return indent;
  }

  void _readParagraph(
    String content, {
    required bool quoted,
    required bool open,
  }) {
    final item = _listItem.firstMatch(content);
    if (item != null && (!open || _headingOrItem.hasMatch(content))) {
      _paragraphQuoted = quoted;
      final spaces = item[3]!.length;
      _itemIndent =
          item[1]!.length + item[2]!.length + (spaces > 4 ? 1 : spaces);
      return;
    }
    final text = _isParagraphText(content, open: open);
    if (!text || !open) _itemIndent = null;
    _paragraphQuoted = text ? quoted : null;
  }
}

// Only a fence of the same character, at least as long, closes a code block.
String? _fenceAfter(String? open, String line) {
  final marker = _fenceLine.firstMatch(line)?[1];
  if (open == null) return marker;
  final closes =
      marker != null &&
      marker[0] == open[0] &&
      marker.length >= open.length &&
      line.trim() == marker;
  return closes ? null : open;
}

bool _isParagraphText(String content, {required bool open}) {
  if (content.trim().isEmpty ||
      _thematicBreak.hasMatch(content) ||
      _headingOrItem.hasMatch(content)) {
    return false;
  }
  return open ||
      !(_indentedCode.hasMatch(content) || _orderedItem.hasMatch(content));
}

/// Fixes double-encoded HTML entities inside `<code>` elements.
///
/// The markdown pipeline escapes `<` → `&lt;`, then the code-block renderer
/// re-escapes → `&amp;lt;`. This collapses one layer: `&amp;lt;` → `&lt;`,
/// leaving valid single-encoded HTML for the renderer.
String fixDoubleEncodedCodeBlocks(String html) {
  return html.replaceAllMapped(_codeContentPattern, (match) {
    final openTag = match.group(1)!;
    final content = match
        .group(2)!
        .replaceAllMapped(_doubleEncodedEntity, (m) => '&${m.group(1)}');
    final closeTag = match.group(3)!;
    return '$openTag$content$closeTag';
  });
}
