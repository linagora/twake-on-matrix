import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:record/record.dart';
import 'package:social_media_recorder/screen/social_media_recorder.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/data/direct_chat/repositories/direct_chat_repository_impl.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_device_verifycation_banner/chat_device_verification_banner_state.dart';
import 'package:twake_chat/pages/chat/chat_device_verifycation_banner/chat_device_verification_banner_view_model.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_controller.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_view.dart';
import 'package:twake_chat/pages/chat_draft/providers/is_user_blocked_provider.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/emoji_data_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';

import '../../fake_record_platform.dart';

const _bob = '@bob:s';

const _emojiData = EmojiData(
  categories: [
    Category(id: 'people', emojiIds: ['smile']),
  ],
  emojis: {
    'smile': Emoji(
      id: 'smile',
      name: 'Smile',
      keywords: {'smile'},
      skins: [Skin(unified: '1f604', native: '😄')],
      version: 1,
    ),
  },
);

class _StubContacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const []);
}

class _NoDeviceBanner extends ChatDeviceVerificationBannerViewModel {
  @override
  DevicesBannerState build(Client client) => DevicesBannerInitialState();
}

class _FakeRoom extends Fake implements Room {
  _FakeRoom(this.id);

  @override
  final String id;

  @override
  String get name => 'room';

  @override
  final Client client = _EchoClient();

  final sentTexts = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #sendEvent) {
      return super.noSuchMethod(invocation);
    }
    final content = invocation.positionalArguments.first as Map;
    sentTexts.add(content['body'] as String);
    return Future<String?>.value('event');
  }
}

class _EchoClient extends Fake implements Client {
  @override
  final onTimelineEvent = CachedStreamController<Event>();

  @override
  String? get userID => '@me:example.org';
}

class _FakeClient extends Fake implements Client {
  _FakeClient(this.room);

  final _FakeRoom room;

  @override
  Room? getRoomById(String id) => id == room.id ? room : null;
}

class _GatedRepository extends Fake implements DirectChatRepository {
  final calls = <Completer<String>>[];

  @override
  Future<String> createDirectChat({required String contactMxId}) {
    final call = Completer<String>();
    calls.add(call);
    return call.future;
  }

  @override
  bool isUsableDirectChat({
    required String roomId,
    required String contactMxId,
  }) => true;
}

class _FakeUnblock extends Fake implements UnblockUserInteractor {}

class _Screen {
  _Screen(this.tester);

  final WidgetTester tester;
  final room = _FakeRoom('!r:s');
  final repository = _GatedRepository();
  final opened = <String>[];
  late final ProviderContainer container;

  Future<void> pump() async {
    getIt.registerSingleton<UnblockUserInteractor>(_FakeUnblock());
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    getIt.registerSingleton(const SearchEngine());
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        contactsControllerProvider.overrideWith(_StubContacts.new),
        emojiDataProvider.overrideWith((ref) => _emojiData),
        activeMatrixClientProvider.overrideWithValue(_FakeClient(room)),
        directChatRepositoryProvider.overrideWithValue(repository),
        chatDeviceVerificationBannerViewModelProvider.overrideWith(
          _NoDeviceBanner.new,
        ),
        isUserBlockedProvider(_bob).overrideWith((ref) => Stream.value(false)),
        matrixUserProfileProvider(_bob).overrideWith((ref) async => null),
        contactDisplayProvider(
          _bob,
        ).overrideWith((ref) => Future.error(StateError('no profile'))),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          routerConfig: router,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  late final GoRouter router = _router();

  GoRouter _router() => GoRouter(
    initialLocation: '/draftChat',
    routes: [
      GoRoute(
        path: '/draftChat',
        builder: (_, _) =>
            const DraftChat(contact: PresentationContact(matrixId: _bob)),
      ),
      GoRoute(
        path: '/rooms/:roomid',
        builder: (_, state) {
          opened.add(state.pathParameters['roomid']!);
          return const SizedBox();
        },
      ),
    ],
  );

  bool get isSending =>
      container.read(draftChatControllerProvider(_bob)).isSending;

  Future<void> send() async {
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
  }

  bool get ignoresTaps => tester
      .widgetList<IgnorePointer>(
        find.ancestor(
          of: find.byType(Scaffold).first,
          matching: find.byType(IgnorePointer),
        ),
      )
      .any((widget) => widget.ignoring);
}

Future<_Screen> _open(WidgetTester tester) async {
  final screen = _Screen(tester);
  addTearDown(getIt.reset);
  await screen.pump();
  return screen;
}

Future<void> _rendersTheComposer(WidgetTester tester) async {
  final screen = await _open(tester);

  expect(find.byType(DraftChatView), findsOneWidget);
  expect(find.byType(TextField), findsOneWidget);
  expect(screen.isSending, isFalse);
  expect(screen.ignoresTaps, isFalse);
}

Future<void> _sendingBlocksThenOpensTheRoom(WidgetTester tester) async {
  final screen = await _open(tester);

  await screen.send();

  expect(screen.repository.calls, hasLength(1));
  expect(screen.isSending, isTrue);
  expect(screen.ignoresTaps, isTrue);

  screen.repository.calls.single.complete('!r:s');
  await tester.pumpAndSettle();

  expect(screen.opened, ['!r:s']);
  expect(screen.room.sentTexts, ['hello']);
}

Future<void> _aFailedSendUnblocks(WidgetTester tester) async {
  final screen = await _open(tester);
  await screen.send();

  screen.repository.calls.single.completeError(StateError('offline'));
  await tester.pumpAndSettle();

  expect(screen.isSending, isFalse);
  expect(screen.ignoresTaps, isFalse);
  expect(screen.opened, isEmpty);
  expect(find.byTooltip('Send'), findsOneWidget);
}

Future<void> Function(WidgetTester) _aDraftUnderAClosedOneIsUnblocked(
  void Function(Completer<String>) endTheClosedSend,
) => (tester) async {
  final screen = await _open(tester);
  unawaited(screen.router.push('/draftChat'));
  await tester.pumpAndSettle();
  await screen.send();
  screen.router.pop();
  await tester.pumpAndSettle();
  expect(screen.ignoresTaps, isTrue);

  endTheClosedSend(screen.repository.calls.single);
  await tester.pumpAndSettle();

  expect(screen.isSending, isFalse);
  expect(screen.ignoresTaps, isFalse);
  expect(screen.opened, isEmpty);
  expect(screen.room.sentTexts, isEmpty);
};

Future<void> _leavingAfterTheEmojiPickerRaisesNothing(
  WidgetTester tester,
) async {
  final screen = await _open(tester);
  tester
          .state<DraftChatScreenState>(find.byType(DraftChat))
          .showEmojiPickerComposerNotifier
          .value =
      true;
  await tester.pump();
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: tester.getCenter(find.byType(EmojiPicker)));
  await tester.pump();

  await mouse.moveTo(Offset.zero);
  await tester.pump();
  GoRouter.of(tester.element(find.byType(DraftChatView))).go('/rooms/!r:s');
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 2));

  expect(screen.opened, ['!r:s']);
  expect(find.byType(DraftChatView), findsNothing);
  expect(tester.takeException(), isNull);
}

Finder _iconButton(String imagePath) => find.byWidgetPredicate(
  (widget) => widget is TwakeIconButton && widget.imagePath == imagePath,
);

Future<void> _aHoldShowsNoTapControls(WidgetTester tester) async {
  PlatformInfos.isTestingForAndroid = true;
  addTearDown(() => PlatformInfos.isTestingForAndroid = false);
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await _open(tester);

  tester
      .widget<SocialMediaRecorder>(find.byType(SocialMediaRecorder))
      .startRecording!();
  await tester.pump();

  expect(_iconButton(Assets.images.icDeleteRecorderWeb.path), findsNothing);
  expect(_iconButton(Assets.images.icSend.path), findsNothing);
}

Future<void> _aRecordingUnderOneSecondCreatesNoRoom(WidgetTester tester) async {
  final temp = Directory.systemTemp.createTempSync('draft_voice_test_');
  final recorder = FakeRecordPlatform();
  final originalRecorder = RecordPlatform.instance;
  final originalPaths = PathProviderPlatform.instance;
  RecordPlatform.instance = recorder;
  PathProviderPlatform.instance = FakePathProvider(temp.path);
  addTearDown(() {
    RecordPlatform.instance = originalRecorder;
    PathProviderPlatform.instance = originalPaths;
    temp.deleteSync(recursive: true);
  });
  final screen = await _open(tester);
  await tester.tap(_iconButton(Assets.images.icRecorder.path));
  await tester.pump();
  expect(recorder.starts, 1);

  await tester.tap(_iconButton(Assets.images.icSend.path));
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }

  expect(screen.repository.calls, isEmpty, reason: 'nothing is sent');
  expect(temp.listSync(), isEmpty, reason: 'the file is dropped');
  expect(recorder.recording, isFalse);
  expect(_iconButton(Assets.images.icRecorder.path), findsOneWidget);
}

void main() {
  testWidgets(
    'a hold recording shows neither Cancel nor Send of the tap path',
    _aHoldShowsNoTapControls,
  );
  testWidgets(
    'a recording under one second is cancelled, not sent',
    _aRecordingUnderOneSecondCreatesNoRoom,
  );
  testWidgets(
    'the draft screen renders with the composer',
    _rendersTheComposer,
  );
  testWidgets(
    'sending blocks the screen, then opens the room with the text',
    _sendingBlocksThenOpensTheRoom,
  );
  testWidgets(
    'a failed send unblocks the screen and keeps the text',
    _aFailedSendUnblocks,
  );
  testWidgets(
    'a draft under a closed one is unblocked when the closed send fails',
    _aDraftUnderAClosedOneIsUnblocked(
      (call) => call.completeError(StateError('offline')),
    ),
  );
  testWidgets(
    'a draft under a closed one is unblocked when the closed send succeeds',
    _aDraftUnderAClosedOneIsUnblocked((call) => call.complete('!r:s')),
  );
  testWidgets(
    'leaving the screen within a second of the pointer leaving the emoji '
    'picker raises nothing',
    _leavingAfterTheEmojiPickerRaisesNothing,
  );
}
