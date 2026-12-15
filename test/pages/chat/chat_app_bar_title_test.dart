import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_app_bar_title.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/pages/chat/chat_app_bar_title_style.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/avatar/avatar_with_kind_badge.dart';

UnifiedContact _contact(String matrixId, String displayName) =>
    UnifiedContact(matrixId: matrixId, canonicalDisplayName: displayName);

class _FakeGroupRoom extends Fake implements Room {
  _FakeGroupRoom({this.createType});

  final String? createType;

  @override
  Uri? get avatar => null;

  @override
  String? get directChatMatrixID => null;

  @override
  bool get isAbandonedDMRoom => false;

  @override
  StrippedStateEvent? getState(String typeKey, [String stateKey = '']) =>
      typeKey == EventTypes.RoomCreate
      ? StrippedStateEvent(
          type: EventTypes.RoomCreate,
          content: {'type': ?createType},
          senderId: '@owner:server.tld',
          stateKey: '',
        )
      : null;
}

Future<void> _pumpHeaderAvatar(WidgetTester tester, Room room) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: ChatAppBarAvatar(room: room, name: 'Team'),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('ChatAppBarAvatar', () {
    setUpAll(() {
      if (!GetIt.instance.isRegistered<ResponsiveUtils>()) {
        GetIt.instance.registerSingleton(ResponsiveUtils());
      }
    });

    testWidgets('build_whenVoiceRoom_showsTheVoiceRoomMark', (tester) async {
      await _pumpHeaderAvatar(
        tester,
        _FakeGroupRoom(createType: 'app.twake.chat.voice_room'),
      );

      final avatar = tester.widget<AvatarWithKindBadge>(
        find.byType(AvatarWithKindBadge),
      );
      expect(avatar.badge, AvatarKindBadge.voice);
    });

    testWidgets('build_whenVoiceRoom_keepsTheHeaderInitialsSize', (
      tester,
    ) async {
      await _pumpHeaderAvatar(
        tester,
        _FakeGroupRoom(createType: 'app.twake.chat.voice_room'),
      );

      expect(
        tester.widget<Avatar>(find.byType(Avatar)).fontSize,
        ChatAppBarTitleStyle.avatarFontSize,
      );
    });

    testWidgets('build_whenOrdinaryGroup_showsNoMark', (tester) async {
      await _pumpHeaderAvatar(tester, _FakeGroupRoom());

      expect(find.byType(AvatarWithKindBadge), findsNothing);
    });
  });

  group('resolveChatAppBarTitle', () {
    test('returns fallbackRoomName when directChatMatrixId is null', () {
      final name = resolveChatAppBarTitle(
        directChatMatrixId: null,
        fallbackRoomName: 'Team #42',
        localizedRoomName: 'Ignored',
        contacts: const [],
      );
      expect(name, 'Team #42');
    });

    test('returns localizedRoomName when directChatMatrixId is null and '
        'no fallbackRoomName is provided', () {
      final name = resolveChatAppBarTitle(
        directChatMatrixId: null,
        fallbackRoomName: null,
        localizedRoomName: 'Room loc',
        contacts: const [],
      );
      expect(name, 'Room loc');
    });

    test(
      'returns the displayName of the matching contact for a direct chat',
      () {
        final name = resolveChatAppBarTitle(
          directChatMatrixId: '@alice:m.org',
          fallbackRoomName: null,
          localizedRoomName: 'fallback',
          contacts: [
            _contact('@bob:m.org', 'Bob'),
            _contact('@alice:m.org', 'Alice'),
          ],
        );
        expect(name, 'Alice');
      },
    );

    test(
      'falls back to localizedRoomName when no contact matches the matrixId',
      () {
        final name = resolveChatAppBarTitle(
          directChatMatrixId: '@missing:m.org',
          fallbackRoomName: null,
          localizedRoomName: 'Fallback room',
          contacts: [_contact('@alice:m.org', 'Alice')],
        );
        expect(name, 'Fallback room');
      },
    );

    test('returns the first matching contact in iteration order when multiple '
        'contacts share the same matrixId', () {
      final name = resolveChatAppBarTitle(
        directChatMatrixId: '@shared:m.org',
        fallbackRoomName: null,
        localizedRoomName: 'Fallback',
        contacts: [
          _contact('@shared:m.org', 'From source A'),
          _contact('@shared:m.org', 'From source B'),
        ],
      );
      expect(name, 'From source A');
    });
  });
}
