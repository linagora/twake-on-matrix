import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'support/receive_sharing_intent_harness.dart';

/// Need (PR #4081, thread on receive_sharing_intent_mixin.dart): when no file
/// of a share can be read but the share also carries a text (a link sent with
/// a preview image), the text is shared, as a text shared alone would be. The
/// user is still told the file could not be opened.
void main() {
  late FakeMatrixState matrix;

  setUp(() {
    mockAppLinksChannels();
    PlatformInfos.isTestingForIOS = true;
    matrix = FakeMatrixState();
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    }
  });

  tearDown(() {
    PlatformInfos.isTestingForIOS = false;
    getIt.unregister<ResponsiveUtils>();
  });

  Future<void> receive(
    WidgetTester tester,
    List<SharedMediaFile> entries,
  ) async {
    final stream = StreamController<List<SharedMediaFile>>();
    addTearDown(stream.close);
    ReceiveSharingIntent.setMockValues(
      initialMedia: const [],
      mediaStream: stream.stream,
    );
    final state = await pumpSharingHost(tester, matrix);
    await tester.runAsync(() async {
      await state.setupSharingIntentStreams();
      stream.add(entries);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
  }

  testWidgets('no file can be read but a text came with it: the text is '
      'shared and the user is told', (tester) async {
    await receive(tester, [
      SharedMediaFile(
        path: 'content://provider/preview.jpg',
        type: SharedMediaType.unreadable,
      ),
      SharedMediaFile(
        path: 'look at this https://twake.app',
        type: SharedMediaType.text,
        mimeType: 'text/plain',
      ),
    ]);

    expect(matrix.shareContent, {
      'msgtype': 'm.text',
      'body': 'look at this https://twake.app',
    });
    expect(matrix.shareContentList, isEmpty);
    expect(find.text('1 file could not be opened'), findsOneWidget);
  });

  testWidgets('no file can be read and no text: nothing is shared', (
    tester,
  ) async {
    await receive(tester, [
      SharedMediaFile(
        path: 'content://provider/preview.jpg',
        type: SharedMediaType.unreadable,
      ),
    ]);

    expect(matrix.shareContent, isNull);
    expect(matrix.shareContentList, isEmpty);
  });

  /// What a cancelled share left in the app: `shareTo` sends the list first,
  /// so a stale list would drop the text of the next share.
  group('a new share replaces what an earlier one left pending', () {
    void leaveStaleFileShare() => matrix.shareContentList = [
      {'msgtype': 'm.file', 'file': 'cancelled'},
    ];

    final textShares = {
      'a text alone': [
        SharedMediaFile(
          path: 'look at this',
          type: SharedMediaType.text,
          mimeType: 'text/plain',
        ),
      ],
      'a text and a file that cannot be read': [
        SharedMediaFile(
          path: 'content://provider/preview.jpg',
          type: SharedMediaType.unreadable,
        ),
        SharedMediaFile(
          path: 'look at this',
          type: SharedMediaType.text,
          mimeType: 'text/plain',
        ),
      ],
    };

    for (final share in textShares.entries) {
      testWidgets('${share.key} replaces a cancelled file share', (
        tester,
      ) async {
        leaveStaleFileShare();

        await receive(tester, share.value);

        expect(matrix.shareContentList, isEmpty);
        expect(matrix.shareContent, {
          'msgtype': 'm.text',
          'body': 'look at this',
        });
      });
    }

    testWidgets('a file replaces a cancelled text share', (tester) async {
      matrix.shareContent = {'msgtype': 'm.text', 'body': 'cancelled'};
      final file = File('${Directory.systemTemp.path}/replaces_text_share.txt')
        ..writeAsStringSync('hello');
      addTearDown(file.deleteSync);

      await receive(tester, [
        SharedMediaFile(path: file.path, type: SharedMediaType.file),
      ]);

      expect(matrix.shareContent, isNull);
      expect(matrix.shareContentList, hasLength(1));
    });
  });
}
