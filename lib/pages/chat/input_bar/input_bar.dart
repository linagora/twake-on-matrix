// ignore_for_file: deprecated_member_use
// TODO: When changing from RawKeyboardListener to KeyboardListener, the keyboard up and down not working anymore. We will dive deeper into this issue later.

import 'dart:async';
import 'dart:io';

import 'package:emojis/emoji.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/utils/search/search_options.dart';
import 'package:twake_chat/pages/chat/command_hints.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_list.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar_shortcut.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar_style.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';
import 'package:twake_chat/presentation/mixins/paste_image_mixin.dart';
import 'package:twake_chat/utils/clipboard.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/context_menu_builder_ios_paste_without_permission.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:flutter/foundation.dart' show Uint8List, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' as service;
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:super_clipboard/super_clipboard.dart' show ClipboardReader;

class InputBar extends StatefulWidget {
  final Room? room;
  final int? minLines;
  final int? maxLines;
  final TextInputType keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? typeAheadFocusNode;
  final FocusNode? rawKeyboardFocusNode;
  final TextEditingController? controller;
  final AutoScrollController? suggestionScrollController;
  final FocusSuggestionController focusSuggestionController;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final ValueKey? typeAheadKey;
  final ValueNotifier<bool>? showEmojiPickerNotifier;
  final SuggestionsController<Map<String, String?>>? suggestionsController;
  final bool isDraftChat;
  final ValueChanged<List<MatrixFile>>? onPasteImages;
  final Future<List<BotCommand>> Function()? loadBotCommands;

  const InputBar({
    this.room,
    this.minLines,
    this.maxLines,
    this.keyboardType = TextInputType.text,
    this.onSubmitted,
    this.typeAheadFocusNode,
    this.controller,
    this.decoration = const InputDecoration(),
    this.onChanged,
    this.autofocus = false,
    this.textInputAction,
    this.suggestionScrollController,
    required this.focusSuggestionController,
    this.typeAheadKey,
    this.rawKeyboardFocusNode,
    this.suggestionsController,
    this.showEmojiPickerNotifier,
    this.isDraftChat = false,
    this.onPasteImages,
    this.loadBotCommands,
    super.key,
  });

  static const debounceDuration = Duration(milliseconds: 50);

  static const debounceDurationTap = Duration(milliseconds: 100);

  @override
  State<InputBar> createState() => _InputBarState();
}

class _InputBarState extends State<InputBar> with PasteImageMixin {
  final textFieldScrollController = ScrollController();
  final _ownSuggestionsController =
      SuggestionsController<Map<String, String?>>();

  SuggestionsController<Map<String, String?>> get _suggestionsController =>
      widget.suggestionsController ?? _ownSuggestionsController;

  Room? _botCommandsRoom;
  List<BotCommand> _botCommands = const [];

  List<BotCommand> _knownBotCommands(Room room) =>
      identical(room, _botCommandsRoom) ? _botCommands : const [];

  @override
  void dispose() {
    textFieldScrollController.dispose();
    _ownSuggestionsController.dispose();
    super.dispose();
  }

  static const _roomMentionSuggestion = {
    'type': 'room_mention',
    'mention': '@room',
    'displayname': '@room',
  };

  static bool _isRoomMentionQuery(String query) =>
      query.isNotEmpty &&
      [
        'room',
        'all',
        'everyone',
      ].any((word) => word.startsWith(query.toLowerCase()));

  static final _commandQuery = RegExp(r'^/([^\s/]*)$');

  RegExpMatch? _commandMatch() {
    final selection = widget.controller!.selection;
    if (!selection.isCollapsed || selection.baseOffset < 0) return null;
    return _commandQuery.firstMatch(
      widget.controller!.text.substring(0, selection.baseOffset),
    );
  }

  List<Map<String, String?>> getSuggestions(
    String text, {
    List<BotCommand> botCommands = const [],
  }) {
    if (widget.controller!.selection.baseOffset !=
            widget.controller!.selection.extentOffset ||
        widget.controller!.selection.baseOffset < 0) {
      return []; // no entries if there is selected text
    }
    final searchText = widget.controller!.text.substring(
      0,
      widget.controller!.selection.baseOffset,
    );
    final List<Map<String, String?>> ret = <Map<String, String?>>[];
    const maxResults = 30;
    final engine = getIt.get<SearchEngine>();
    const opts = SearchOptions(diacriticSensitive: false);

    final commandMatch = _commandQuery.firstMatch(searchText);
    if (commandMatch != null && widget.room != null) {
      for (final command in botCommands) {
        if (engine.matchesText(commandMatch[1]!, command.name, options: opts)) {
          ret.add({
            'type': 'command',
            'name': command.invocation,
            'description': command.description.isEmpty
                ? command.syntax
                : command.description,
          });
        }

        if (ret.length > maxResults) return ret;
      }
      for (final command in widget.room!.client.commands.keys) {
        if (engine.matchesText(commandMatch[1]!, command, options: opts)) {
          ret.add({'type': 'command', 'name': command});
        }

        if (ret.length > maxResults) return ret;
      }
    }
    if (widget.room?.isDirectChat ?? false) return ret;
    final emojiMatch = RegExp(
      r'(?:\s|^):(?:([-\w\p{L}]+)~)?([-\w\p{L}]+)$',
      unicode: true,
    ).firstMatch(searchText);
    if (emojiMatch != null && widget.room != null) {
      final packSearch = emojiMatch[1];
      final emoteSearch = emojiMatch[2]!.toLowerCase();
      final emotePacks = widget.room!.getImagePacks(ImagePackUsage.emoticon);
      if (packSearch == null || packSearch.isEmpty) {
        for (final pack in emotePacks.entries) {
          for (final emote in pack.value.images.entries) {
            if (engine.matchesText(emoteSearch, emote.key, options: opts)) {
              ret.add({
                'type': 'emote',
                'name': emote.key,
                'pack': pack.key,
                'pack_avatar_url': pack.value.pack.avatarUrl?.toString(),
                'pack_display_name': pack.value.pack.displayName ?? pack.key,
                'mxc': emote.value.url.toString(),
              });
            }
            if (ret.length > maxResults) {
              break;
            }
          }
          if (ret.length > maxResults) {
            break;
          }
        }
      } else if (emotePacks[packSearch] != null) {
        for (final emote in emotePacks[packSearch]!.images.entries) {
          if (engine.matchesText(emoteSearch, emote.key, options: opts)) {
            ret.add({
              'type': 'emote',
              'name': emote.key,
              'pack': packSearch,
              'pack_avatar_url': emotePacks[packSearch]!.pack.avatarUrl
                  ?.toString(),
              'pack_display_name':
                  emotePacks[packSearch]!.pack.displayName ?? packSearch,
              'mxc': emote.value.url.toString(),
            });
          }
          if (ret.length > maxResults) {
            break;
          }
        }
      }
      // aside of emote packs, also propose normal (tm) unicode emojis
      final matchingUnicodeEmojis = Emoji.all()
          .where(
            (element) => [
              element.name,
              ...element.keywords,
            ].any((kw) => engine.matchesText(emoteSearch, kw, options: opts)),
          )
          .toList();
      // sort by the index of the search term in the name in order to have
      // best matches first
      // (thanks for the hint by github.com/nextcloud/circles devs)
      matchingUnicodeEmojis.sort((a, b) {
        final indexA = a.name.indexOf(emoteSearch);
        final indexB = b.name.indexOf(emoteSearch);
        if (indexA == -1 || indexB == -1) {
          if (indexA == indexB) return 0;
          if (indexA == -1) {
            return 1;
          } else {
            return 0;
          }
        }
        return indexA.compareTo(indexB);
      });
      for (final emoji in matchingUnicodeEmojis) {
        ret.add({
          'type': 'emoji',
          'emoji': emoji.char,
          // don't include sub-group names, splitting at `:` hence
          'label': '${emoji.char} - ${emoji.name.split(':').first}',
          'current_word': ':$emoteSearch',
        });
        if (ret.length > maxResults) {
          break;
        }
      }
    }

    // It ensures that the username starts with the @ symbol,
    // is preceded by either a space or appears at the beginning of a line,
    // and captures the username (excluding the @ symbol) for further use
    final userMatch = RegExp(
      r'(?:\s|^)@([-\w\p{L}]*)$',
      unicode: true,
    ).firstMatch(searchText);
    if (userMatch != null && widget.room != null) {
      final query = userMatch[1]!;
      final userId = widget.room!.client.userID;
      final canMentionRoom =
          userId != null && widget.room!.canSendNotification(userId);
      final usersStart = ret.length;
      final users = widget.room!
          .getParticipants()
          .where((user) => user.senderId != widget.room!.client.userID)
          .toList();
      for (final user in users) {
        if (engine.matchesText(query, user.displayName ?? '', options: opts) ||
            engine.matchesText(query, user.id.split(':')[0], options: opts)) {
          ret.add({
            'type': 'user',
            'mxid': user.id,
            'mention': user.mention,
            'displayname': user.displayName,
            'avatar_url': user.avatarUrl?.toString(),
          });
        }
        if (ret.length > maxResults) {
          break;
        }
      }
      // After the members, so that Enter never notifies everyone by mistake.
      if (canMentionRoom &&
          (_isRoomMentionQuery(query) ||
              (query.isEmpty && ret.length > usersStart))) {
        ret.add(_roomMentionSuggestion);
      }
    }
    final roomMatch = RegExp(
      r'(?:\s|^)#([-\w\p{L}]+)$',
      unicode: true,
    ).firstMatch(searchText);
    if (roomMatch != null && widget.room != null) {
      final roomSearch = roomMatch[1]!;
      final eligibleRooms = widget.room!.client.joinedOrInvitedRooms
          .where((r) => r.getState(EventTypes.RoomTombstone) == null)
          .toList();
      final matchedRooms = engine.matchAnyField(
        roomSearch,
        eligibleRooms,
        fieldExtractors: [
          (Room room) {
            final state = room.getState(EventTypes.RoomCanonicalAlias);
            final alias = state?.content['alias'];
            final altAlias = state?.content['alt_aliases'];
            return [
              if (alias is String) alias,
              if (altAlias is List) ...altAlias.whereType<String>(),
            ];
          },
          (Room room) => [room.name],
        ],
        options: opts,
      );
      for (final r in matchedRooms) {
        ret.add({
          'type': 'room',
          'mxid': (r.canonicalAlias.isNotEmpty) ? r.canonicalAlias : r.id,
          'displayname': r.getLocalizedDisplayname(),
          'avatar_url': r.avatar?.toString(),
        });
        if (ret.length > maxResults) {
          break;
        }
      }
    }
    return ret;
  }

  void insertSuggestion(Map<String, String?> suggestion) {
    if (widget.room!.isDirectChat &&
        !widget.isDraftChat &&
        suggestion['type'] != 'command') {
      return;
    }
    final text = widget.controller!.text;
    final cursor = widget.controller!.selection.baseOffset;
    final replaceText = text.substring(0, cursor);
    var startText = '';
    var afterText = text.substring(cursor);
    // The inserted text already ends with a space.
    if (afterText.startsWith(' ')) afterText = afterText.substring(1);
    var insertText = '';
    if (suggestion['type'] == 'command') {
      insertText = '${suggestion['name']!} ';
      startText = replaceText.replaceAllMapped(
        _commandQuery,
        (Match m) => '/$insertText',
      );
    }
    if (suggestion['type'] == 'emoji') {
      insertText = '${suggestion['emoji']!} ';
      startText = replaceText.replaceAllMapped(
        suggestion['current_word']!,
        (Match m) => insertText,
      );
    }
    if (suggestion['type'] == 'emote' && widget.room != null) {
      var isUnique = true;
      final insertEmote = suggestion['name'];
      final insertPack = suggestion['pack'];
      final emotePacks = widget.room!.getImagePacks(ImagePackUsage.emoticon);
      for (final pack in emotePacks.entries) {
        if (pack.key == insertPack) {
          continue;
        }
        for (final emote in pack.value.images.entries) {
          if (emote.key == insertEmote) {
            isUnique = false;
            break;
          }
        }
        if (!isUnique) {
          break;
        }
      }
      insertText = ':${isUnique ? '' : '${insertPack!}~'}$insertEmote: ';
      startText = replaceText.replaceAllMapped(
        RegExp(r'(\s|^)(:(?:[-\w\p{L}]+~)?[-\w\p{L}]+)$', unicode: true),
        (Match m) => '${m[1]}$insertText',
      );
    }
    if (suggestion['type'] == 'user' || suggestion['type'] == 'room_mention') {
      insertText = '${suggestion['mention']!} ';

      // match and capture usernames that start with the @ symbol,
      // where the @ symbol is either preceded by a whitespace character
      // or appears at the beginning of a line.
      startText = replaceText.replaceAllMapped(
        RegExp(r'(\s|^)(@[-\w\p{L}]*)$', unicode: true),
        (Match m) => '${m[1]}$insertText',
      );
    }
    if (suggestion['type'] == 'room') {
      insertText = '${suggestion['mxid']!} ';
      startText = replaceText.replaceAllMapped(
        RegExp(r'(\s|^)(#[-\w\p{L}]+)$', unicode: true),
        (Match m) => '${m[1]}$insertText',
      );
    }
    if (insertText.isNotEmpty && startText.isNotEmpty) {
      widget.controller!.text = startText + afterText;
      widget.controller!.selection = TextSelection(
        baseOffset: startText.length,
        extentOffset: startText.length,
      );
    }
  }

  void _onEnter(String text) {
    if (widget.focusSuggestionController.suggestions.isNotEmpty) {
      insertSuggestion(
        widget.focusSuggestionController.suggestions[widget
            .focusSuggestionController
            .currentIndex
            .value],
      );
    } else {
      widget.onSubmitted?.call(text);
    }
  }

  KeyEventResult _onBlockUpDownArrowEvent(FocusNode _, RawKeyEvent event) {
    if (event.isKeyPressed(service.LogicalKeyboardKey.arrowUp) ||
        event.isKeyPressed(service.LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onIgnoreUpDownArrowEvent(FocusNode _, RawKeyEvent event) {
    return KeyEventResult.ignored;
  }

  void onRawKeyEvent(RawKeyEvent event) {
    if (widget.focusSuggestionController.hasSuggestions) {
      widget.typeAheadFocusNode?.onKey = _onBlockUpDownArrowEvent;
      if (event.isKeyPressed(service.LogicalKeyboardKey.arrowUp)) {
        widget.focusSuggestionController.up();
      } else if (event.isKeyPressed(service.LogicalKeyboardKey.arrowDown)) {
        widget.focusSuggestionController.down();
      }
    } else {
      widget.typeAheadFocusNode?.onKey = _onIgnoreUpDownArrowEvent;
    }
  }

  void _handleSuggestionsCallbackWeb(List<Map<String, String?>> suggestions) {
    if (suggestions.isNotEmpty) {
      _suggestionsController.open();
    } else {
      _suggestionsController.close();
      if (PlatformInfos.isDesktop ||
          widget.showEmojiPickerNotifier?.value == false) {
        widget.typeAheadFocusNode?.requestFocus();
      }
    }
  }

  Future<bool> _pasteClipboardImages(ClipboardReader reader) async {
    final onPasteImages = widget.onPasteImages;
    if (onPasteImages == null ||
        !await TwakeClipboard.instance.isReadableImageFormat(
          clipboardReader: reader,
        )) {
      return false;
    }
    final images = await TwakeClipboard.instance.pasteImagesUsingBytes(
      reader: reader,
    );
    final pasted = images?.nonNulls.toList() ?? [];
    if (pasted.isEmpty) return false;
    onPasteImages(pasted);
    return true;
  }

  Future<void> _onContentInserted(
    service.KeyboardInsertedContent content,
  ) async {
    final bytes = content.data ?? await _takeInsertedFile(content.uri);
    if (bytes == null || !mounted) return;
    widget.onPasteImages?.call([
      MatrixFile.fromMimeType(
        bytes: bytes,
        name: 'pasted',
        mimeType: content.mimeType,
      ),
    ]);
  }

  Future<Uint8List?> _takeInsertedFile(String uri) async {
    if (!PlatformInfos.isIOS || !uri.startsWith('file://')) return null;
    try {
      final file = File.fromUri(Uri.parse(uri));
      final bytes = await file.readAsBytes();
      await file.delete();
      return bytes;
    } catch (e, s) {
      Logs().e('InputBar::_takeInsertedFile(): $e', e, s);
      if (mounted) {
        TwakeSnackBar.show(context, L10n.of(context)!.pasteImageFailed);
      }
      return null;
    }
  }

  // An open box, even empty, makes flutter_typeahead move focus to it on Arrow Up.
  // Returning null, not [], makes the box search again when a tap reopens it.
  List<Map<String, String?>>? _closeEmptySuggestions() {
    _suggestionsController.close(retainFocus: true);
    widget.focusSuggestionController.suggestions = [];
    return null;
  }

  void _handleSuggestionsCallbackMobile() {
    if (widget.showEmojiPickerNotifier?.value == false) {
      widget.typeAheadFocusNode?.requestFocus();
    }
  }

  List<Map<String, String?>>? _suggest(String text) {
    final room = widget.room;
    final loadBotCommands = widget.loadBotCommands;
    final isCommand = loadBotCommands != null && _commandMatch() != null;
    if (room == null || (room.isDirectChat && !isCommand)) {
      return _closeEmptySuggestions();
    }
    if (!isCommand) return _showSuggestions(text);
    unawaited(_loadBotCommands(room, loadBotCommands));
    return _showSuggestions(text, botCommands: _knownBotCommands(room));
  }

  Future<void> _loadBotCommands(
    Room room,
    Future<List<BotCommand>> Function() load,
  ) async {
    try {
      final commands = await load();
      if (!mounted || listEquals(commands, _knownBotCommands(room))) return;
      _botCommandsRoom = room;
      _botCommands = commands;
      _suggestionsController.refresh();
      if (_commandMatch() != null &&
          _suggestionsController.focusState.hasFocus) {
        _suggestionsController.open();
      }
    } on Exception catch (error, stackTrace) {
      Logs().w('InputBar: bot commands not loaded', error, stackTrace);
    }
  }

  List<Map<String, String?>>? _showSuggestions(
    String text, {
    List<BotCommand> botCommands = const [],
  }) {
    final suggestions = getSuggestions(text, botCommands: botCommands);
    if (suggestions.isEmpty) _closeEmptySuggestions();
    if (PlatformInfos.isMobile) {
      _handleSuggestionsCallbackMobile();
    }

    if (PlatformInfos.isDesktop) {
      _handleSuggestionsCallbackWeb(suggestions);
    }
    widget.focusSuggestionController.suggestions = suggestions;
    return suggestions.isEmpty ? null : suggestions;
  }

  @override
  Widget build(BuildContext context) {
    return InputBarShortcuts(
      controller: widget.controller,
      focusSuggestionController: widget.focusSuggestionController,
      scrollController: textFieldScrollController,
      room: widget.room,
      onEnter: _onEnter,
      child: RawKeyboardListener(
        key: widget.typeAheadKey,
        focusNode: widget.rawKeyboardFocusNode ?? FocusNode(),
        onKey: (event) {
          onRawKeyEvent(event);
        },
        child: TypeAheadField<Map<String, String?>>(
          direction: VerticalDirection.up,
          hideOnEmpty: true,
          hideOnLoading: true,
          hideOnSelect: false,
          debounceDuration: InputBar.debounceDuration,
          autoFlipDirection: true,
          scrollController: widget.suggestionScrollController,
          suggestionsController: _suggestionsController,
          controller: widget.controller,
          focusNode: widget.typeAheadFocusNode,
          builder: (context, controller, focusNode) => RightClickFocus(
            focusNode: focusNode,
            child: TextField(
              minLines: widget.minLines,
              maxLines: widget.maxLines,
              keyboardType: widget.keyboardType,
              textInputAction: widget.textInputAction,
              scrollController: textFieldScrollController,
              autofocus: widget.autofocus,
              style: InputBarStyle.getTypeAheadTextStyle(context),
              controller: controller,
              decoration: widget.decoration,
              focusNode: focusNode,
              onChanged: (text) {
                _suggestionsController.open();
                widget.onChanged?.call(text);
              },
              contextMenuBuilder: PlatformInfos.isDesktop
                  ? null
                  : (context, editableTextState) =>
                        mobileTwakeContextMenuBuilder(
                          context,
                          editableTextState,
                          onPasteImage: widget.onPasteImages == null
                              ? null
                              : _pasteClipboardImages,
                        ),
              contentInsertionConfiguration: widget.onPasteImages == null
                  ? null
                  : ContentInsertionConfiguration(
                      onContentInserted: _onContentInserted,
                    ),
              onTap: () async {
                await Future.delayed(InputBar.debounceDurationTap);
                FocusScope.of(context).requestFocus(focusNode);
              },
              onSubmitted: PlatformInfos.isMobile
                  ? (text) {
                      if (widget.onSubmitted != null) {
                        widget.onSubmitted!(text);
                      }
                    }
                  : null,
              textCapitalization: TextCapitalization.sentences,
            ),
          ),
          suggestionsCallback: _suggest,
          itemBuilder: (context, suggestion) => SuggestionTile(
            suggestion: suggestion,
            client: Matrix.of(context).client,
          ),
          onSelected: insertSuggestion,
          errorBuilder: (BuildContext context, Object? error) =>
              const SizedBox.shrink(),
          loadingBuilder: (BuildContext context) => const SizedBox.shrink(),
          // fix loading briefly flickering a dark box
          emptyBuilder: (BuildContext context) => const SizedBox.shrink(),
          // fix loading briefly showing no suggestions
          listBuilder: (context, widgets) => FocusSuggestionList(
            items: widgets,
            scrollController: widget.suggestionScrollController,
            focusSuggestionController: widget.focusSuggestionController,
          ),
        ),
      ),
    );
  }
}

class PasteIntent extends Intent {
  const PasteIntent();
}

class CopyIntent extends Intent {
  const CopyIntent();
}

class NewLineIntent extends Intent {}

class SubmitLineIntent extends Intent {}

class SuggestionTile extends StatelessWidget {
  const SuggestionTile({super.key, required this.suggestion, this.client});

  final Map<String, String?> suggestion;
  final Client? client;

  @override
  Widget build(BuildContext context) {
    if (suggestion['type'] == 'command') {
      final command = suggestion['name']!;
      final hint =
          suggestion['description'] ?? commandHint(L10n.of(context)!, command);
      return Tooltip(
        height: InputBarStyle.suggestionSize,
        message: hint,
        waitDuration: const Duration(days: 1), // don't show on hover
        child: Container(
          padding: const EdgeInsetsDirectional.all(4.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '/$command',
                style: const TextStyle(fontFamily: 'monospace'),
              ),
              Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }
    if (suggestion['type'] == 'emoji') {
      final label = suggestion['label']!;
      return Tooltip(
        height: InputBarStyle.suggestionSize,
        message: label,
        waitDuration: const Duration(days: 1), // don't show on hover
        child: Container(
          padding: const EdgeInsetsDirectional.all(4.0),
          child: Text(label, style: const TextStyle(fontFamily: 'monospace')),
        ),
      );
    }
    if (suggestion['type'] == 'emote') {
      return Container(
        padding: const EdgeInsetsDirectional.all(4.0),
        height: InputBarStyle.suggestionSize,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            MxcImage(
              uri: suggestion['mxc'] is String
                  ? Uri.parse(suggestion['mxc'] ?? '')
                  : null,
              width: InputBarStyle.suggestionAvatarSize,
              height: InputBarStyle.suggestionAvatarSize,
            ),
            const SizedBox(width: 6),
            Text(suggestion['name']!),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Opacity(
                  opacity: suggestion['pack_avatar_url'] != null ? 0.8 : 0.5,
                  child: suggestion['pack_avatar_url'] != null
                      ? Avatar(
                          mxContent: Uri.tryParse(
                            suggestion.tryGet<String>('pack_avatar_url') ?? '',
                          ),
                          name: suggestion.tryGet<String>('pack_display_name'),
                          size: InputBarStyle.suggestionAvatarSize * 0.9,
                          fontSize:
                              InputBarStyle.suggestionAvatarFontSize * 0.9,
                        )
                      : Text(suggestion['pack_display_name']!),
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (suggestion['type'] == 'user' ||
        suggestion['type'] == 'room' ||
        suggestion['type'] == 'room_mention') {
      final isRoomMention = suggestion['type'] == 'room_mention';
      final url = Uri.parse(suggestion['avatar_url'] ?? '');
      return Container(
        padding: const EdgeInsetsDirectional.all(8.0),
        height: InputBarStyle.suggestionSize,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (isRoomMention)
              Icon(
                Icons.groups_outlined,
                size: InputBarStyle.suggestionAvatarSize,
                color: Theme.of(context).colorScheme.onSurface,
              )
            else
              Avatar(
                mxContent: url,
                name:
                    suggestion.tryGet<String>('displayname') ??
                    suggestion.tryGet<String>('mxid'),
                size: InputBarStyle.suggestionAvatarSize,
                fontSize: InputBarStyle.suggestionAvatarFontSize,
              ),
            const SizedBox(width: InputBarStyle.suggestionTileAvatarTextGap),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      suggestion['displayname'] ?? suggestion['mxid']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      maxLines: 1,
                      isRoomMention
                          ? L10n.of(context)!.mentionRoomHint
                          : suggestion['mxid']!,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: LinagoraRefColors.material().tertiary[30],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
