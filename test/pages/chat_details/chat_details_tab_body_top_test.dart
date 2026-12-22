import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/domain/app_state/room/timeline_search_event_state.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/domain/usecase/room/block_user_interactor.dart';
import 'package:twake_chat/domain/usecase/room/timeline_search_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/domain/usecase/user_info/get_user_info_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

import '../../utils/app_font.dart';
import 'chat_details_share_link_test.mocks.dart';
import 'room_mobile_notifications/fake_mobile_notifications_repository.dart';

const _roomId = '!room:example.com';
const _bob = '@bob:example.com';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

class _NoContacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const []);
}

class _BobInfo extends Fake implements GetUserInfoInteractor {
  @override
  Stream<Either<Failure, Success>> execute({String? userId}) => Stream.value(
    Right(GetUserInfoSuccess(const UserInfo(emails: ['bob@example.org']))),
  );
}

class _Block extends Fake implements BlockUserInteractor {}

class _Unblock extends Fake implements UnblockUserInteractor {}

class _OnePicture extends Fake implements TimelineSearchEventInteractor {
  _OnePicture(this.picture);

  final Event picture;

  @override
  Stream<Either<Failure, Success>> execute({
    required Timeline timeline,
    required bool Function(Event) searchFunc,
    required int requestHistoryCount,
    required int maxHistoryRequests,
    String? sinceEventId,
    int? limit,
  }) => Stream.value(Right(TimelineSearchEventSuccess(events: [picture])));
}

MockRoom _room() {
  final client = MockClient();
  final room = MockRoom();
  when(client.getRoomById(_roomId)).thenReturn(room);
  when(client.onEvent).thenReturn(CachedStreamController());
  when(client.onSync).thenReturn(CachedStreamController());
  when(client.ignoredUsers).thenReturn([]);
  when(room.id).thenReturn(_roomId);
  when(room.client).thenReturn(client);
  when(room.onUpdate).thenReturn(CachedStreamController());
  when(room.canInvite).thenReturn(true);
  when(room.ownPowerLevel).thenReturn(PowerLevel(100));
  when(room.getParticipants()).thenReturn([]);
  when(room.summary).thenReturn(RoomSummary.fromJson({}));
  when(room.getLocalizedDisplayname(any)).thenReturn('Group');
  when(room.getTimeline()).thenAnswer((_) async => MockTimeline());
  when(
    room.unsafeGetUserFromMemoryOrFallback(any),
  ).thenReturn(User(_bob, room: room, displayName: 'Bob Test'));
  return room;
}

enum _Info {
  group,
  contact;

  Widget get view => switch (this) {
    group => const ChatDetails(roomId: _roomId, isInStack: true),
    contact => const ChatProfileInfo(
      roomId: _roomId,
      contact: PresentationContact(matrixId: _bob, displayName: 'Bob Test'),
      onBack: null,
      onSearch: null,
      isInStack: true,
      isDraftInfo: false,
    ),
  };

  Finder get firstRow => switch (this) {
    group => find.ancestor(
      of: find.text('Add members'),
      matching: find.byType(InkWell),
    ),
    contact => find.byType(MxcImage).last,
  };
}

void _registerServices(MockRoom room) {
  final picture = Event(
    content: {'body': 'photo.jpg', 'msgtype': MessageTypes.Image},
    type: EventTypes.Message,
    eventId: r'$picture',
    senderId: _bob,
    originServerTs: DateTime(2026),
    room: room,
  );
  GetIt.instance
    ..registerSingleton(ResponsiveUtils())
    ..registerSingleton<GetUserInfoInteractor>(_BobInfo())
    ..registerSingleton<BlockUserInteractor>(_Block())
    ..registerSingleton<UnblockUserInteractor>(_Unblock())
    ..registerSingleton<TimelineSearchEventInteractor>(_OnePicture(picture));
  addTearDown(GetIt.instance.reset);
}

Future<void> _pump(WidgetTester tester, _Info info, double scale) async {
  tester.view.physicalSize = const Size(402, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final room = _room();
  _registerServices(room);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        matrixClientProvider.overrideWithValue(room.client),
        activeUserIdProvider.overrideWithValue('@me:example.com'),
        contactsControllerProvider.overrideWith(_NoContacts.new),
        mobileNotificationsRepositoryProvider.overrideWithValue(
          FakeMobileNotificationsRepository(),
        ),
      ],
      child: Provider<MatrixState>.value(
        value: _FakeMatrixState(room.client),
        child: Builder(
          builder: (context) => MaterialApp(
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            theme: TwakeThemes.buildTheme(context, Brightness.light, null),
            home: Scaffold(body: info.view),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  tester.takeException();
}

Future<void> _collapseHeader(WidgetTester tester) async {
  final scroll = tester.state<NestedScrollViewState>(
    find.byType(NestedScrollView),
  );
  scroll.outerController.jumpTo(
    scroll.outerController.position.maxScrollExtent,
  );
  await tester.pump();
  tester.takeException();
}

double _rowBelowTabs(WidgetTester tester, _Info info) =>
    tester.getRect(info.firstRow).top -
    tester.getRect(find.byType(TabBar)).bottom;

void _largeTextTests(_Info info, double scale) {
  final on = 'on ${info.name} info at text scale $scale';

  testWidgets('the first row starts right under the tabs $on', (tester) async {
    await _pump(tester, info, scale);

    expect(_rowBelowTabs(tester, info), inInclusiveRange(-0.5, 5));
  });

  testWidgets('the first row stays right under the tabs once the header is '
      'scrolled away $on', (tester) async {
    await _pump(tester, info, scale);

    await _collapseHeader(tester);

    expect(_rowBelowTabs(tester, info), inInclusiveRange(-0.5, 5));
  });
}

void _usualTextTest(_Info info) {
  testWidgets('on ${info.name} info at text scale 1 the first row stays 50 px '
      'below the top of the tab bar', (tester) async {
    await _pump(tester, info, 1);
    double offset() =>
        tester.getRect(info.firstRow).top -
        tester.getRect(find.byType(TabBar)).top;

    expect(offset(), moreOrLessEquals(50, epsilon: 0.5));
    await _collapseHeader(tester);
    expect(offset(), moreOrLessEquals(50, epsilon: 0.5));
  });
}

void main() {
  setUpAll(loadAppFont);

  for (final info in _Info.values) {
    for (final scale in [1.94, 3.12]) {
      _largeTextTests(info, scale);
    }
    _usualTextTest(info);
  }
}
