import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/repository/media/media_repository.provider.dart';
import 'package:twake_chat/domain/model/media/url_preview.dart';
import 'package:twake_chat/pages/chat/events/event_video_player.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview_item.dart';

import '../../domain/preview_url/fake_media_repository.dart';

final _videoOgPayload = UrlPreview(
  siteName: 'YouTube',
  title: 'Soviet Grooves from the 60s-70s',
  description: 'A funky vinyl mix of tracks.',
  imageUrl: 'mxc://example.org/thumbnail',
  imageWidth: 1280,
  imageHeight: 720,
);

Future<void> _pumpPreview(
  WidgetTester tester,
  String link, {
  UrlPreview? payload,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: ProviderContainer.test(
        overrides: [
          mediaRepositoryProvider.overrideWithValue(
            FakeMediaRepository(
              onGetUrlPreview: (_) async => payload ?? _videoOgPayload,
            ),
          ),
        ],
        retry: (_, _) => null,
      ),
      child: MaterialApp(
        locale: const Locale('en'),
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: TwakeLinkPreviewItem(ownMessage: false, previewLink: link),
        ),
      ),
    ),
  );
  await tester.pump();
}

String? _textOf(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data;

void main() {
  group('[WIDGET TEST] - TwakeLinkPreviewItem YouTube link\n', () {
    _videoLinkTests();
    _videoPayloadEdgeCaseTests();
    _textScaleTests();
    _missingSiteNameTests();
  });

  group(
    '[WIDGET TEST] - TwakeLinkPreviewItem non-YouTube link\n',
    _nonVideoLinkTests,
  );
}

void _videoLinkTests() {
  for (final link in [
    'https://www.youtube.com/watch?v=h8htSF9X5sE',
    'https://youtu.be/XcOHiGonWwU?si=g3ZyyGHxLyyACyby',
    'https://m.youtube.com/watch?v=h8htSF9X5sE',
    'https://www.youtube.com/shorts/h8htSF9X5sE',
    'https://www.youtube.com/live/h8htSF9X5sE',
    'https://music.youtube.com/watch?v=h8htSF9X5sE',
    'https://www.youtube.com/watch?v=%FF',
  ]) {
    testWidgets('GIVEN the og: payload of $link\n'
        'THEN it shows the site name, the title and the thumbnail\n'
        'AND a play overlay on the thumbnail', (tester) async {
      await _pumpPreview(tester, link);

      expect(_textOf(tester, LinkPreviewBuilder.siteNameKey), 'YouTube');
      expect(
        _textOf(tester, LinkPreviewBuilder.titleKey),
        'Soviet Grooves from the 60s-70s',
      );
      final subtitle = tester.widget<Text>(
        find.byKey(LinkPreviewBuilder.subtitleKey),
      );
      expect(subtitle.data, 'A funky vinyl mix of tracks.');
      expect(subtitle.maxLines, 1);
      expect(find.byType(MxcImage), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(LinkPreviewBuilder.thumbnailClipKey),
          matching: find.byType(CenterVideoButton),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

void _videoPayloadEdgeCaseTests() {
  testWidgets('GIVEN the generic YouTube page without a thumbnail\n'
      'THEN it keeps the link icon, the title and two description lines\n'
      'AND shows no site name and no play overlay', (tester) async {
    await _pumpPreview(
      tester,
      'https://youtu.be/XcOHiGonWwU',
      payload: UrlPreview(
        siteName: 'YouTube',
        title: '- YouTube',
        description: 'Enjoy the videos and music you love.',
      ),
    );

    expect(find.byKey(LinkPreviewBuilder.imageDefaultKey), findsOneWidget);
    expect(find.byType(CenterVideoButton), findsNothing);
    expect(find.byKey(LinkPreviewBuilder.siteNameKey), findsNothing);
    expect(_textOf(tester, LinkPreviewBuilder.titleKey), '- YouTube');
    expect(
      tester.widget<Text>(find.byKey(LinkPreviewBuilder.subtitleKey)).maxLines,
      2,
    );
  });
  testWidgets('GIVEN a YouTube og: payload whose only name is the site name\n'
      'THEN it shows that name once, as the title\n'
      'AND keeps two description lines', (tester) async {
    await _pumpPreview(
      tester,
      'https://www.youtube.com/watch?v=h8htSF9X5sE',
      payload: UrlPreview(
        siteName: 'YouTube',
        description: 'Enjoy the videos and music you love.',
        imageUrl: 'mxc://example.org/thumbnail',
        imageWidth: 1280,
        imageHeight: 720,
      ),
    );

    expect(find.byKey(LinkPreviewBuilder.siteNameKey), findsNothing);
    expect(_textOf(tester, LinkPreviewBuilder.titleKey), 'YouTube');
    expect(
      tester.widget<Text>(find.byKey(LinkPreviewBuilder.subtitleKey)).maxLines,
      2,
    );
  });
}

void _textScaleTests() {
  testWidgets('GIVEN the YouTube og: payload at text scale 1.1\n'
      'THEN the site name, title and description fit in the row', (
    tester,
  ) async {
    await _pumpPreview(
      tester,
      'https://www.youtube.com/watch?v=h8htSF9X5sE',
      payload: UrlPreview(
        siteName: 'YouTube',
        title: 'A video title long enough to wrap onto a second line here',
        description: 'A description long enough to be cut on its line.',
        imageUrl: 'mxc://example.org/thumbnail',
        imageWidth: 1280,
        imageHeight: 720,
      ),
      textScale: 1.1,
    );

    expect(find.byKey(LinkPreviewBuilder.siteNameKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _nonVideoLinkTests() {
  for (final link in [
    'https://example.org/article',
    'https://notyoutube.com/watch?v=h8htSF9X5sE',
    'https://www.youtube.com/@linagora',
    'https://www.youtube.com/playlist?list=PL1234567890',
    'https://www.youtube.com/watch',
    'https://www.youtube.com/',
    'https://youtu.be/',
    'https://example.org/%FF',
  ]) {
    testWidgets('GIVEN the same og: payload for $link\n'
        'THEN it keeps the title, description and thumbnail\n'
        'AND shows no site name and no play overlay', (tester) async {
      await _pumpPreview(tester, link);

      expect(
        _textOf(tester, LinkPreviewBuilder.titleKey),
        'Soviet Grooves from the 60s-70s',
      );
      final subtitle = tester.widget<Text>(
        find.byKey(LinkPreviewBuilder.subtitleKey),
      );
      expect(subtitle.data, 'A funky vinyl mix of tracks.');
      expect(subtitle.maxLines, 2);
      expect(find.byType(MxcImage), findsOneWidget);
      expect(find.byKey(LinkPreviewBuilder.siteNameKey), findsNothing);
      expect(find.byType(CenterVideoButton), findsNothing);
    });
  }
}

void _missingSiteNameTests() {
  for (final siteName in [null, '']) {
    testWidgets('GIVEN a YouTube og: payload with site name "$siteName"\n'
        'THEN it shows no site name row\n'
        'AND keeps two description lines', (tester) async {
      await _pumpPreview(
        tester,
        'https://www.youtube.com/watch?v=h8htSF9X5sE',
        payload: UrlPreview(
          siteName: siteName,
          title: 'Soviet Grooves from the 60s-70s',
          description: 'A funky vinyl mix of tracks.',
          imageUrl: 'mxc://example.org/thumbnail',
          imageWidth: 1280,
          imageHeight: 720,
        ),
      );

      expect(find.byKey(LinkPreviewBuilder.siteNameKey), findsNothing);
      expect(
        tester
            .widget<Text>(find.byKey(LinkPreviewBuilder.subtitleKey))
            .maxLines,
        2,
      );
      expect(find.byType(CenterVideoButton), findsOneWidget);
    });
  }
}
