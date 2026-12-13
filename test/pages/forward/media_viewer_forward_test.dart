import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/forward/forward.dart';
import 'package:twake_chat/presentation/mixins/media_viewer_app_bar_mixin.dart';
import 'package:twake_chat/presentation/mixins/save_file_to_twake_downloads_folder_mixin.dart';
import 'package:twake_chat/presentation/mixins/save_media_to_gallery_android_mixin.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../fake_client.dart';
import '../../providers/fake_active_account.dart';

class _Viewer extends StatefulWidget {
  const _Viewer(this.event);

  final Event event;

  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer>
    with
        SaveFileToTwakeAndroidDownloadsFolderMixin,
        SaveMediaToGalleryAndroidMixin,
        MediaViewerAppBarMixin {
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => forwardAction(context, widget.event),
    child: const Text('forward'),
  );
}

void main() {
  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDownAll(() => GetIt.instance.reset());

  testWidgets('forwarding from a media viewer copies no relation nor batch', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.reset);
    final image = Event(
      content: {
        'msgtype': 'm.image',
        'body': 'cat.png',
        'url': 'mxc://example.org/cat',
        'app.twake.chat.batch': 'b1',
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$parent'},
        },
      },
      type: EventTypes.Message,
      eventId: r'$image',
      senderId: '@a:x',
      originServerTs: DateTime(2026, 12, 8),
      room: Room(
        id: '!r:x',
        client: Client('viewer-forward-test', database: MockDatabase()),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: activeAccountOverrides(null),
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: _Viewer(image)),
        ),
      ),
    );
    await tester.tap(find.text('forward'));
    await tester.pumpAndSettle();

    expect(tester.widget<Forward>(find.byType(Forward)).messages, [
      {'msgtype': 'm.image', 'body': 'cat.png', 'url': 'mxc://example.org/cat'},
    ]);
  });
}
