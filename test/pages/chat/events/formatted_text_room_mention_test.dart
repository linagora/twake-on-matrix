import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/formatted_text_widget.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../../fake_client.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

const _admin = '@admin:example.org';
const _member = '@member:example.org';
const _primary = Color(0xFF0A84FF);

Event _event(
  Room room, {
  required String sender,
  required Map<String, Object?> content,
}) => Event(
  type: EventTypes.Message,
  content: {'msgtype': MessageTypes.Text, ...content},
  senderId: sender,
  originServerTs: DateTime(2026, 12, 2),
  eventId: '\$${content.hashCode}',
  room: room,
);

Future<void> _pump(WidgetTester tester, Event event, {Widget? body}) =>
    tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: const ColorScheme.light(primary: _primary),
            extensions: [LinagoraTextThemeExtension.material()],
          ),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Provider<MatrixState>.value(
            value: _FakeMatrixState(event.room.client),
            child: Scaffold(
              body: body ?? FormattedTextWidget(event: event, fontSize: 15),
            ),
          ),
        ),
      ),
    );

class _FakeUrlLauncherPlatform extends UrlLauncherPlatform {
  final launches = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add(url);
    return true;
  }
}

Color? _colorOf(WidgetTester tester, String text) =>
    _colorsOf(tester, text).nonNulls.firstOrNull;

List<Color?> _colorsOf(WidgetTester tester, String text) {
  final colors = <Color?>[];
  for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
    richText.text.visitChildren((span) {
      if (span is TextSpan && span.text == text) colors.add(span.style?.color);
      return true;
    });
  }
  return colors;
}

void main() {
  late Room room;

  setUpAll(() async {
    final client = await getClient();
    room = Room(id: '!group:example.org', client: client);
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomPowerLevels,
        content: {
          'users': {_admin: 100},
        },
        senderId: _admin,
        stateKey: '',
      ),
    );
  });

  group('@room mention', () {
    final roomMention = {
      'body': '@room the release is out',
      'm.mentions': {'room': true},
    };

    test('counts when the sender may notify the room', () {
      expect(
        _event(room, sender: _admin, content: roomMention).isRoomMention,
        isTrue,
      );
    });

    test('does not count when the sender may not notify the room', () {
      expect(
        _event(room, sender: _member, content: roomMention).isRoomMention,
        isFalse,
      );
    });

    test('falls back to the body when m.mentions is absent', () {
      expect(
        _event(
          room,
          sender: _admin,
          content: {'body': '@room hi'},
        ).isRoomMention,
        isTrue,
      );
    });

    test('follows m.mentions over the body when present', () {
      expect(
        _event(
          room,
          sender: _admin,
          content: {'body': '@room hi', 'm.mentions': <String, Object?>{}},
        ).isRoomMention,
        isFalse,
      );
    });

    testWidgets('is drawn like a mention in a plain message', (tester) async {
      await _pump(tester, _event(room, sender: _admin, content: roomMention));

      expect(_colorOf(tester, '@room'), _primary);
    });

    testWidgets('is drawn like a mention in a formatted message', (
      tester,
    ) async {
      await _pump(
        tester,
        _event(
          room,
          sender: _admin,
          content: {
            ...roomMention,
            'format': 'org.matrix.custom.html',
            'formatted_body': '@room the <b>release</b> is out',
          },
        ),
      );

      expect(_colorOf(tester, '@room'), _primary);
    });

    testWidgets('stays as typed inside code', (tester) async {
      await _pump(
        tester,
        _event(
          room,
          sender: _admin,
          content: {
            ...roomMention,
            'format': 'org.matrix.custom.html',
            'formatted_body':
                '@room see <code>@room</code> and '
                '<pre><code class="language-dart">@room</code></pre>',
          },
        ),
      );

      expect(_colorsOf(tester, '@room'), [
        _primary,
        isNot(_primary),
        isNot(_primary),
      ]);
    });

    testWidgets('keeps a bare link tappable in a plain message', (
      tester,
    ) async {
      final platform = _FakeUrlLauncherPlatform();
      UrlLauncherPlatform.instance = platform;
      const url = 'https://example.org';
      const body = '@room $url';
      final event = _event(
        room,
        sender: _admin,
        content: {...roomMention, 'body': body},
      );
      await _pump(
        tester,
        event,
        body: TwakeLinkPreview(
          event: event,
          localizedBody: body,
          ownMessage: false,
          fontSize: 15,
        ),
      );

      final rect = tester.getRect(
        find.textContaining(url, findRichText: true).first,
      );
      await tester.tapAt(rect.centerRight - const Offset(20, 0));
      await tester.pumpAndSettle();

      expect(_colorOf(tester, '@room'), _primary);
      expect(platform.launches, [url]);
    });

    testWidgets('leaves a > inside a link address alone', (tester) async {
      final platform = _FakeUrlLauncherPlatform();
      UrlLauncherPlatform.instance = platform;
      const url = 'https://example.org/?q=>@room';
      await _pump(
        tester,
        _event(
          room,
          sender: _admin,
          content: {
            ...roomMention,
            'format': 'org.matrix.custom.html',
            'formatted_body': '@room <a href="$url">open</a>',
          },
        ),
      );

      final rect = tester.getRect(
        find.textContaining('open', findRichText: true).first,
      );
      await tester.tapAt(rect.centerRight - const Offset(10, 0));
      await tester.pumpAndSettle();

      expect(platform.launches, [Uri.parse(url).toString()]);
      expect(_colorOf(tester, '@room'), _primary);
    });

    testWidgets('stays plain text when the sender may not notify the room', (
      tester,
    ) async {
      await _pump(tester, _event(room, sender: _member, content: roomMention));

      expect(_colorOf(tester, '@room'), isNot(_primary));
    });
  });
}
