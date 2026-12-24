import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart' as provider;
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/di/global/network_di.dart';
import 'package:twake_chat/domain/activity/usecases/watch_unread_mention_count_use_case.provider.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';
import 'package:twake_chat/providers/room_list/folded_spaces_controller.dart';
import 'package:twake_chat/providers/room_list/folders_controller.dart';
import 'package:twake_chat/providers/room_list/room_list_providers.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';
import '../../providers/fake_active_account.dart';
import 'chat_list_header_test_harness.dart';

class _LoadingClient extends Client {
  _LoadingClient()
    : super('testclient', database: EventIdListDatabase(const []));

  @override
  String? get prevBatch => 's1';

  @override
  Future<void>? get accountDataLoading => null;
}

class _NoFold extends FoldedSpacesController {
  @override
  Future<Set<String>> build() async => <String>{};
}

void main() {
  setUpHeaderTests();
  setUpAll(
    () => VisibilityDetectorController.instance.updateInterval = Duration.zero,
  );

  setUp(() {
    getIt
      ..registerSingleton<Dio>(Dio(), instanceName: NetworkDI.homeServerDioName)
      ..registerSingleton(MemCacheStore());
  });
  tearDown(() async {
    getIt
      ..unregister<Dio>(instanceName: NetworkDI.homeServerDioName)
      ..unregister<MemCacheStore>();
  });

  testWidgets('leaving the chat list while its rooms are still loading '
      'raises no error once they arrive', (tester) async {
    tester.view.physicalSize = mobileSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = (await tester.runAsync(() async {
      final c = _LoadingClient();
      FakeMatrixApi.client = c;
      c.httpClient = FakeMatrixApi();
      await c.checkHomeserver(
        Uri.parse('https://fakeServer.notExisting'),
        checkWellKnown: false,
      );
      await c.init(
        newToken: 'abcd',
        newUserID: '@admin:fakeServer',
        newHomeserver: c.homeserver,
        newDeviceName: 'Text Matrix Client',
        newDeviceID: 'GHTYAJCE',
      );
      c.rooms.clear();
      return c;
    }))!;
    final loaded = Completer<void>();
    client.roomsLoading = loaded.future;
    final matrix = FakeMatrixState(client);
    final container = ProviderContainer.test(
      overrides: [
        connectionLossProvider.overrideWith(
          (_) => Stream.value(ConnectionLoss.none),
        ),
        ...activeAccountOverrides(client),
        roomListContentProvider.overrideWith(
          (ref, _) => const RoomListContent(
            visible: [],
            foldedSpaceIds: {},
            joinableBySpace: {},
          ),
        ),
        roomListFoldersProvider.overrideWithValue(const []),
        foldedSpacesControllerProvider.overrideWith(_NoFold.new),
        unreadMentionCountProvider.overrideWith(
          (_) => const Stream<int>.empty(),
        ),
      ],
    );
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await tester.pumpWidget(
      provider.Provider<MatrixState>.value(
        value: matrix,
        child: UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: ChatList(
              activeRoomIdNotifier: ValueNotifier(null),
              scrollController: scrollController,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    loaded.complete();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
  });
}
