import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/matrix.dart';

class _FakeClient extends Fake implements Client {
  @override
  String? get userID => '@me:example.org';

  @override
  Map<String, CommandExecutionCallback> get commands => {
    'me': (_, _) => null,
    'leave': (_, _) => null,
  };
}

class _FakeRoom extends Fake implements Room {
  _FakeRoom({required this.isDirectChat});

  @override
  final bool isDirectChat;

  @override
  final Client client = _FakeClient();

  @override
  bool canSendNotification(String userid, {String notificationType = 'room'}) =>
      false;

  @override
  List<User> getParticipants([
    List<Membership> membershipFilter = const [Membership.join],
  ]) => [User('@alice:example.org', displayName: 'alice', room: this)];
}

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      'FakeMatrixState';
}

const _commands = [
  BotCommand(
    botId: '@bot_me:example.org',
    name: 'status',
    syntax: 'status',
    description: 'How the assistant is doing',
  ),
  BotCommand(
    botId: '@bot_me:example.org',
    name: 'set-home',
    syntax: 'set-home {room}',
    description: '',
  ),
];

Future<(TextEditingController, SuggestionsController<Map<String, String?>>)>
_pumpInputBar(
  WidgetTester tester, {
  required bool isDirectChat,
  Future<List<BotCommand>> Function()? loadBotCommands,
  FocusSuggestionController? highlighted,
  FocusNode? focusNode,
  TextEditingController? textController,
}) async {
  if (!getIt.isRegistered<SearchEngine>()) {
    getIt.registerSingleton(const SearchEngine());
  }
  final room = _FakeRoom(isDirectChat: isDirectChat);
  final controller = textController ?? TextEditingController();
  final showEmojiPicker = ValueNotifier(false);
  final suggestionsController = SuggestionsController<Map<String, String?>>();
  if (textController == null) addTearDown(controller.dispose);
  addTearDown(() {
    suggestionsController.dispose();
    showEmojiPicker.dispose();
  });
  await tester.pumpWidget(
    Provider<MatrixState>.value(
      value: _FakeMatrixState(room.client),
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: InputBar(
              room: room,
              controller: controller,
              typeAheadFocusNode: focusNode,
              showEmojiPickerNotifier: showEmojiPicker,
              suggestionsController: suggestionsController,
              focusSuggestionController:
                  highlighted ?? FocusSuggestionController(),
              loadBotCommands: loadBotCommands,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byType(TextField));
  await tester.pump(const Duration(milliseconds: 200));
  return (controller, suggestionsController);
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

List<String?> _names(
  SuggestionsController<Map<String, String?>> suggestionsController,
) => [
  for (final suggestion in suggestionsController.suggestions ?? [])
    suggestion['name'],
];

void main() {
  for (final isDirectChat in [true, false]) {
    final kind = isDirectChat ? 'direct chat' : 'group';

    testWidgets('in a $kind, "/" lists the bot commands with their description '
        'beside the built-in ones', (tester) async {
      final (_, suggestions) = await _pumpInputBar(
        tester,
        isDirectChat: isDirectChat,
        loadBotCommands: () async => _commands,
      );

      await _type(tester, '/');

      expect(_names(suggestions), ['status', 'set-home', 'me', 'leave']);
      expect(find.text('How the assistant is doing'), findsOneWidget);
      expect(find.text('set-home {room}'), findsOneWidget);
    });
  }

  testWidgets('a bot command picked in a direct chat is written', (
    tester,
  ) async {
    final (controller, _) = await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () async => _commands,
    );

    await _type(tester, '/set-');
    await tester.pumpAndSettle();
    await tester.tap(find.text('/set-home'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(controller.text, '/set-home ');
  });

  testWidgets('commands with the same name are told apart by their literal '
      'words', (tester) async {
    final (controller, suggestions) = await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () async => const [
        BotCommand(
          botId: '@bot_me:example.org',
          name: 'task',
          syntax: 'task add {title}',
          description: '',
        ),
        BotCommand(
          botId: '@bot_me:example.org',
          name: 'task',
          syntax: 'task done {id}',
          description: '',
        ),
      ],
    );

    await _type(tester, '/ta');
    expect(_names(suggestions), ['task add', 'task done']);

    await tester.pumpAndSettle();
    await tester.tap(find.text('/task done'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.text, '/task done ');
  });

  testWidgets('a command name with a dot is suggested until it is complete', (
    tester,
  ) async {
    final (controller, suggestions) = await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () async => const [
        BotCommand(
          botId: '@bot_me:example.org',
          name: 'ticket.create',
          syntax: 'ticket.create {title}',
          description: '',
        ),
      ],
    );

    await _type(tester, '/ticket.');
    expect(_names(suggestions), ['ticket.create']);

    await tester.pumpAndSettle();
    await tester.tap(find.text('/ticket.create'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.text, '/ticket.create ');
  });

  testWidgets('a direct chat still suggests no member', (tester) async {
    final (_, suggestions) = await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () async => _commands,
    );

    await _type(tester, '@al');

    expect(suggestions.suggestions ?? [], isEmpty);
  });

  testWidgets(
    'a field without bot commands suggests nothing in a direct chat',
    (tester) async {
      final (_, suggestions) = await _pumpInputBar(tester, isDirectChat: true);

      await _type(tester, '/');

      expect(suggestions.suggestions ?? [], isEmpty);
    },
  );

  testWidgets('commands that arrive after the "/" is gone suggest no member', (
    tester,
  ) async {
    final commands = Completer<List<BotCommand>>();
    final highlighted = FocusSuggestionController();
    await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () => commands.future,
      highlighted: highlighted,
    );
    await _type(tester, '/');

    await _type(tester, '@al');
    commands.complete(_commands);
    await tester.pump(const Duration(milliseconds: 200));

    expect(highlighted.suggestions, isEmpty);
  });

  testWidgets('commands that arrive after the field is gone are dropped', (
    tester,
  ) async {
    final commands = Completer<List<BotCommand>>();
    final highlighted = FocusSuggestionController();
    await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () => commands.future,
      highlighted: highlighted,
    );
    await _type(tester, '/');

    await tester.pumpWidget(const SizedBox());
    commands.complete(_commands);
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);
    expect(
      [for (final suggestion in highlighted.suggestions) suggestion['name']],
      ['me', 'leave'],
    );
  });

  testWidgets('built-in commands show at once, bot commands join when they '
      'arrive', (tester) async {
    final commands = Completer<List<BotCommand>>();
    final (_, suggestions) = await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () => commands.future,
    );
    await _type(tester, '/');

    expect(_names(suggestions), ['me', 'leave']);

    commands.complete(_commands);
    await tester.pump(const Duration(milliseconds: 200));

    expect(_names(suggestions), ['status', 'set-home', 'me', 'leave']);
  });

  testWidgets('bot commands that arrive open the list when no built-in one '
      'matched', (tester) async {
    final commands = Completer<List<BotCommand>>();
    await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () => commands.future,
    );
    await _type(tester, '/sta');

    commands.complete(_commands);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(find.text('/status'), findsOneWidget);
  });

  testWidgets('members are suggested while the bot commands still load', (
    tester,
  ) async {
    final (_, suggestions) = await _pumpInputBar(
      tester,
      isDirectChat: false,
      loadBotCommands: () => Completer<List<BotCommand>>().future,
    );
    await _type(tester, '/');
    await _type(tester, '');

    await _type(tester, 'hi @al');

    expect(
      [
        for (final suggestion in suggestions.suggestions ?? [])
          suggestion['mxid'],
      ],
      ['@alice:example.org'],
    );
  });

  testWidgets(
    'commands that arrive after the slash is gone stay off the list',
    (tester) async {
      final commands = Completer<List<BotCommand>>();
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      final (_, suggestions) = await _pumpInputBar(
        tester,
        isDirectChat: false,
        loadBotCommands: () => commands.future,
        focusNode: focusNode,
      );
      await _type(tester, '/');
      await _type(tester, '');
      await _type(tester, 'hi @al');

      commands.complete(_commands);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text('/status'), findsNothing);
      expect(
        [
          for (final suggestion in suggestions.suggestions ?? [])
            suggestion['mxid'],
        ],
        ['@alice:example.org'],
      );
      expect(focusNode.hasFocus, isTrue);
    },
  );

  for (final typed in ['/', '/sta']) {
    testWidgets('commands that arrive after the keyboard is dismissed do not '
        'bring it back, "$typed" typed', (tester) async {
      PlatformInfos.isTestingForIOS = true;
      addTearDown(() => PlatformInfos.isTestingForIOS = false);
      final commands = Completer<List<BotCommand>>();
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      final (_, suggestions) = await _pumpInputBar(
        tester,
        isDirectChat: true,
        loadBotCommands: () => commands.future,
        focusNode: focusNode,
      );
      await _type(tester, typed);

      focusNode.unfocus();
      await tester.pump(const Duration(milliseconds: 200));
      commands.complete(_commands);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(focusNode.hasFocus, isFalse);
      expect(suggestions.isOpen, isFalse);
    });
  }

  testWidgets('a lookup that fails leaves the built-in commands', (
    tester,
  ) async {
    final (_, suggestions) = await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () async => throw Exception('offline'),
    );

    await _type(tester, '/');

    expect(tester.takeException(), isNull);
    expect(_names(suggestions), ['me', 'leave']);
  });

  testWidgets('the bot commands of one room are not offered in another', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () async => _commands,
      textController: controller,
    );
    await _type(tester, '/');

    final (_, suggestions) = await _pumpInputBar(
      tester,
      isDirectChat: true,
      loadBotCommands: () => Completer<List<BotCommand>>().future,
      textController: controller,
    );
    await _type(tester, '/s');
    await _type(tester, '/');

    expect(_names(suggestions), ['me', 'leave']);
  });
}
