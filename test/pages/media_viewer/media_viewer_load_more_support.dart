import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/room/download_media_file_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer_view.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

extension type const MediaId(String value) {}
extension type const MediaAt(int millis) {}
extension type const Count(int value) {}
extension type const PageToken(String value) {}

/// The token a paging request starts from, null for the first request.
extension type const PageFrom(String? token) {
  String get start => token!;
}

const opened = MediaId(r'$opened');
const olderToken = PageToken('older-token');
const newerToken = PageToken('newer-token');

typedef PageAnswer = GetRoomEventsResponse Function(PageFrom from);

PageAnswer always(GetRoomEventsResponse response) =>
    (_) => response;

GetRoomEventsResponse emptyPage(PageFrom from) =>
    GetRoomEventsResponse(start: from.start, chunk: const []);

MatrixEvent _event(MediaId id, MediaAt at, String type, Map content) =>
    MatrixEvent(
      type: type,
      eventId: id.value,
      senderId: '@alice:server',
      originServerTs: DateTime.fromMillisecondsSinceEpoch(at.millis),
      content: Map<String, Object?>.from(content),
    );

MatrixEvent image(MediaId id, MediaAt at) => _event(
  id,
  at,
  EventTypes.Message,
  {'msgtype': MessageTypes.Image, 'body': '${id.value}.png'},
);

MatrixEvent text(MediaId id, MediaAt at) => _event(id, at, EventTypes.Message, {
  'msgtype': MessageTypes.Text,
  'body': id.value,
});

MatrixEvent secret(MediaId id, MediaAt at) =>
    _event(id, at, EventTypes.Encrypted, {'algorithm': 'm.megolm.v1.aes-sha2'});

/// Images above the opened one, `$new0`... from the oldest of them.
List<MatrixEvent> newerImages(Count count) => [
  for (var i = 0; i < count.value; i++)
    image(MediaId('\$new$i'), MediaAt(300 + i)),
];

/// Images below the opened one, `$old0`... from the newest of them.
List<MatrixEvent> olderImages(Count count) => [
  for (var i = 0; i < count.value; i++)
    image(MediaId('\$old$i'), MediaAt(100 - i)),
];

class FakeRoom extends Fake implements Room {
  @override
  String get id => '!room:server';

  bool encryptedRoom = false;

  @override
  bool get encrypted => encryptedRoom;

  @override
  Event? get lastEvent => null;
}

/// Decrypts every encrypted event into the image it stands for.
class FakeEncryption extends Fake implements Encryption {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #decryptRoomEvent) {
      return super.noSuchMethod(invocation);
    }
    final event = invocation.positionalArguments.first as Event;
    return Future.value(
      Event.fromMatrixEvent(
        image(
          MediaId(event.eventId),
          MediaAt(event.originServerTs.millisecondsSinceEpoch),
        ),
        event.room,
      ),
    );
  }
}

/// One direction of paging: counts its requests and answers them.
class Paging {
  Paging(this.fallback);

  /// What a request gets when nothing else is set.
  final Future<GetRoomEventsResponse> fallback;
  int requests = 0;
  Completer<GetRoomEventsResponse>? gate;
  PageAnswer? answer;

  Future<GetRoomEventsResponse> request(PageFrom from) {
    requests++;
    final pending = gate;
    final reply = answer;
    if (pending != null) return pending.future;
    if (reply != null) return Future.value(reply(from));
    return fallback;
  }
}

class FakeClient extends Fake implements Client {
  FakeClient(this.initialContext);

  final EventContext initialContext;
  final olderPage = Completer<GetRoomEventsResponse>();
  late final older = Paging(olderPage.future);
  late final newer = Paging(olderPage.future);
  bool encrypting = false;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final directionIsNewer =
        invocation.positionalArguments.lastOrNull == Direction.f;
    return switch (invocation.memberName) {
      #getRoomEvents => (directionIsNewer ? newer : older).request(
        PageFrom(invocation.namedArguments[#from] as String?),
      ),
      #getEventContext => Future.value(initialContext),
      #encryptionEnabled => encrypting,
      #encryption => encrypting ? FakeEncryption() : null,
      _ => super.noSuchMethod(invocation),
    };
  }
}

class NoDownload extends Fake implements DownloadMediaFileInteractor {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #execute
      ? const Stream<Never>.empty()
      : super.noSuchMethod(invocation);
}

// Same controller and loading logic, without the page view (which needs the
// app's service locator).
class ViewerWithoutUi extends MediaViewer {
  const ViewerWithoutUi({super.key, required super.event});

  @override
  ConsumerState<MediaViewer> createState() => _ControllerWithoutUi();
}

class _ControllerWithoutUi extends MediaViewerController {
  @override
  Widget build(BuildContext context) => const SizedBox();
}

// The real page view and thumbnails, with the app's services faked.
class ViewerWithView extends MediaViewer {
  const ViewerWithView({super.key, required super.event});

  @override
  ConsumerState<MediaViewer> createState() => _ControllerWithView();
}

class _ControllerWithView extends MediaViewerController {
  @override
  Widget build(BuildContext context) => MediaViewerView(controller: this);
}

// Image loading indicators animate forever, so pumpAndSettle never returns.
Future<void> pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

extension ViewerContent on MediaViewerController {
  MediaId get current => MediaId(mediaEvents[currentPage.value].eventId);

  int occurrences(MediaId id) =>
      mediaEvents.where((e) => e.eventId == id.value).length;
}

/// A viewer opened on [opened], with [older] and [newer] around it.
class Scenario {
  Scenario({
    this.older = const [],
    this.newer = const [],
    PageToken? olderEdge,
    PageToken? newerEdge,
  }) : event = image(opened, const MediaAt(200)),
       client = FakeClient(
         EventContext(
           event: image(opened, const MediaAt(200)),
           eventsBefore: older,
           eventsAfter: newer,
           start: olderEdge?.value,
           end: newerEdge?.value,
         ),
       ) {
    addTearDown(() {
      if (!client.olderPage.isCompleted) {
        client.olderPage.complete(emptyPage(const PageFrom('')));
      }
    });
  }

  /// 8 newer images and 1 older one: opening starts an older load.
  factory Scenario.nearOlderEdge() => Scenario(
    older: [image(const MediaId(r'$old'), const MediaAt(100))],
    newer: newerImages(const Count(8)),
    olderEdge: olderToken,
  );

  final List<MatrixEvent> older;
  final List<MatrixEvent> newer;
  final MatrixEvent event;
  final FakeClient client;
  final room = FakeRoom();

  void encrypt() {
    room.encryptedRoom = true;
    client.encrypting = true;
  }

  MaterialApp _app(Widget home, {bool localized = false}) => MaterialApp(
    localizationsDelegates: localized ? L10n.localizationsDelegates : null,
    supportedLocales: localized
        ? L10n.supportedLocales
        : const [Locale('en', 'US')],
    home: home,
  );

  /// The scope is built right in the `pumpWidget` call, where the lint of
  /// Riverpod accepts its overrides.
  Future<void> _mount(
    WidgetTester tester,
    Widget home, {
    bool localized = false,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [activeMatrixClientProvider.overrideWithValue(client)],
      child: _app(home, localized: localized),
    ),
  );

  MediaViewerController _controller(WidgetTester tester, Type viewer) =>
      tester.state<MediaViewerController>(find.byType(viewer));

  Future<MediaViewerController> _mountPlain(WidgetTester tester) async {
    final home = ViewerWithoutUi(event: Event.fromMatrixEvent(event, room));
    await _mount(tester, home);
    return _controller(tester, ViewerWithoutUi);
  }

  /// Two frames after the first build.
  Future<MediaViewerController> open(WidgetTester tester) async {
    final controller = await _mountPlain(tester);
    await tester.pump();
    await tester.pump();
    return controller;
  }

  /// Until every load that follows the opening has finished.
  Future<MediaViewerController> openSettled(WidgetTester tester) async {
    final controller = await _mountPlain(tester);
    await tester.pumpAndSettle();
    return controller;
  }

  /// The real page view, on a phone screen.
  Future<MediaViewerController> openWithView(WidgetTester tester) async {
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    getIt.registerSingleton<DownloadMediaFileInteractor>(NoDownload());
    addTearDown(getIt.reset);
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final home = ViewerWithView(event: Event.fromMatrixEvent(event, room));
    await _mount(tester, home, localized: true);
    await pumpFrames(tester);
    return _controller(tester, ViewerWithView);
  }
}
