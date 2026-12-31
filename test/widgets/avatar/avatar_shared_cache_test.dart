import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/memory/mxc_image_cache_manager.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/image_download_queue.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/avatar/avatar_gradient_placeholder.dart';
import 'package:twake_chat/widgets/avatar/secondary_avatar.dart';

class _FakeClient extends Fake implements Client {
  @override
  Uri? get homeserver => Uri.parse('https://example.org');
}

final _uri = Uri.parse('mxc://localhost/avatar');

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  setUp(() {
    ImageDownloadQueue.instance = ImageDownloadQueue.forTesting();
    MxcImageCacheManager.instance.clear();
  });

  tearDown(() {
    ImageDownloadQueue.resetInstance();
    MxcImageCacheManager.instance.clear();
  });

  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    ProviderScope(
      overrides: [activeMatrixClientProvider.overrideWithValue(_FakeClient())],
      child: MaterialApp(home: child),
    ),
  );

  Future<void> load(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
  }

  SecondaryAvatar header(WidgetTester tester) {
    final controller = AnimationController(vsync: tester);
    addTearDown(controller.dispose);
    return SecondaryAvatar(
      animationController: controller,
      mxContent: _uri,
      name: 'Alice',
    );
  }

  testWidgets('a small avatar of a list shows at once in a header, without '
      'another request', (tester) async {
    var requests = 0;
    final httpClient = MockClient((_) async {
      requests++;
      return http.Response.bytes(_png, 200);
    });

    await http.runWithClient(() async {
      await show(tester, Avatar(mxContent: _uri, name: 'Alice'));
      await load(tester);

      await show(tester, header(tester));
      expect(find.byType(AvatarGradientPlaceholder), findsNothing);
      await load(tester);

      expect(requests, 1);
    }, () => httpClient);
  });

  testWidgets('the thumbnail of a heavy avatar stands in for the original in a '
      'header', (tester) async {
    final heavyJpeg = Uint8List(200 * 1024)..setAll(0, [0xFF, 0xD8]);
    final httpClient = MockClient(
      (request) async => http.Response.bytes(
        request.url.path.contains('thumbnail') ? _png : heavyJpeg,
        200,
      ),
    );

    await http.runWithClient(() async {
      await show(tester, Avatar(mxContent: _uri, name: 'Alice'));
      await load(tester);
      expect(MxcImageCacheManager.instance.getImage('$_uri'), isNull);

      await show(tester, header(tester));
      final image = tester.widget<Image>(find.byType(Image)).image;
      expect((image as MemoryImage).bytes, _png);
      await load(tester);

      expect(MxcImageCacheManager.instance.getImage('$_uri'), heavyJpeg);

      // Back to the list: the avatar keeps its thumbnail.
      await show(tester, Avatar(mxContent: _uri, name: 'Alice'));
      final provider = tester.widget<Image>(find.byType(Image)).image;
      expect(
        ((provider as ResizeImage).imageProvider as MemoryImage).bytes,
        _png,
      );
    }, () => httpClient);
  });
}
