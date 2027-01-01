import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/chat/events/images_builder/message_content_image_builder.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

import '../../../../data/gif_autoplay/fake_gif_autoplay_setting_source.dart';
import '../../../../fake_client.dart';

class _NoUploads extends Fake implements UploadManager {
  @override
  Future<MatrixFile?> getMatrixFile(String eventId, {Room? room}) async => null;
}

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final room = Room(id: '!room:example.org', client: await getClient());

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
  });

  tearDown(getIt.reset);

  Event image(String mimeType) => Event(
    content: {
      'body': 'picture',
      'msgtype': MessageTypes.Image,
      'url': 'mxc://example.org/picture',
      'info': {'h': 100, 'w': 100, 'mimetype': mimeType, 'size': 68},
    },
    type: EventTypes.Message,
    eventId: r'$picture:example.org',
    senderId: '@alice:example.org',
    originServerTs: DateTime(2026),
    room: room,
  );

  Future<void> pumpImage(
    WidgetTester tester,
    FakeGifAutoplaySettingSource account, {
    String mimeType = 'image/gif',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gifAutoplaySettingSourceProvider.overrideWithValue(account),
          uploadManagerProvider.overrideWithValue(_NoUploads()),
        ],
        child: MaterialApp(
          home: Scaffold(body: MessageImageBuilder(event: image(mimeType))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  MxcImage shown(WidgetTester tester) => tester.widget(find.byType(MxcImage));

  for (final enabled in [true, false]) {
    testWidgets('a GIF with autoplay $enabled plays: $enabled', (tester) async {
      await pumpImage(tester, FakeGifAutoplaySettingSource(enabled));

      expect(shown(tester).isThumbnail, !enabled);
    });
  }

  testWidgets('another image stays a thumbnail', (tester) async {
    await pumpImage(
      tester,
      FakeGifAutoplaySettingSource(true),
      mimeType: 'image/png',
    );

    expect(shown(tester).isThumbnail, isTrue);
  });

  testWidgets('a live change loads the other file of the GIF', (tester) async {
    final account = FakeGifAutoplaySettingSource(true);
    await pumpImage(tester, account);
    final playing = tester.state(find.byType(MxcImage));

    account.saved.add(false);
    await tester.pumpAndSettle();

    expect(shown(tester).isThumbnail, isTrue);
    // MxcImage loads in initState only, so it takes a new state to load again.
    expect(tester.state(find.byType(MxcImage)), isNot(same(playing)));
  });
}
