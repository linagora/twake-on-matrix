import 'package:twake_chat/data/repository/media/media_repository.provider.dart';
import 'package:twake_chat/domain/model/media/url_preview.dart';
import 'package:twake_chat/presentation/model/media/url_preview_presentation.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview_item.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview_item_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

import '../../domain/preview_url/fake_media_repository.dart';
import '../../utils/app_theme.dart';

Widget _withRepository(Widget child) => UncontrolledProviderScope(
  container: ProviderContainer.test(
    overrides: [
      mediaRepositoryProvider.overrideWithValue(
        FakeMediaRepository(
          onGetUrlPreview: (_) async =>
              UrlPreview(title: 'Test Title', description: 'Test Description'),
        ),
      ),
    ],
    retry: (_, _) => null,
  ),
  child: child,
);

void main() {
  group('[WIDGET TEST] - LinkPreviewBuilder content\n', () {
    testWidgets('GIVEN no image uri\n'
        'AND no image width and height\n'
        'AND only title and description\n'
        'THEN not display MxcImage widget', (WidgetTester tester) async {
      final urlPreviewPresentation = UrlPreviewPresentation(
        title: 'Test Title',
        description: 'Test Description',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: LinkPreviewBuilder(
              urlPreviewPresentation: urlPreviewPresentation,
            ),
          ),
        ),
      );

      expect(find.byKey(LinkPreviewBuilder.imageDefaultKey), findsOneWidget);

      final paddingTitleFind = find.byKey(LinkPreviewBuilder.paddingTitleKey);
      final paddingSubtitleFind = find.byKey(
        LinkPreviewBuilder.paddingSubtitleKey,
      );

      final Padding paddingTitleWidget = tester.widget(paddingTitleFind);
      final Padding paddingSubtitleWidget = tester.widget(paddingSubtitleFind);

      expect(
        paddingTitleWidget.padding,
        TwakeLinkPreviewItemStyle.paddingTitle,
      );

      expect(
        paddingSubtitleWidget.padding,
        TwakeLinkPreviewItemStyle.paddingSubtitle,
      );

      expect(find.byKey(LinkPreviewBuilder.titleKey), findsOneWidget);
      expect(find.byKey(LinkPreviewBuilder.subtitleKey), findsOneWidget);

      final Text titleTextWidget = tester.widget(
        find.byKey(LinkPreviewBuilder.titleKey),
      );
      final Text subtitleTextWidget = tester.widget(
        find.byKey(LinkPreviewBuilder.subtitleKey),
      );

      expect(titleTextWidget.data, urlPreviewPresentation.title);
      expect(subtitleTextWidget.data, urlPreviewPresentation.description);

      expect(find.byType(MxcImage), findsNothing);
    });

    testWidgets('GIVEN an image uri\n'
        'AND no image width and height\n'
        'AND only title and description\n'
        'THEN not display MxcImage widget', (WidgetTester tester) async {
      final urlPreviewPresentation = UrlPreviewPresentation(
        imageUri: Uri.parse('https://test.com'),
        title: 'Test Title',
        description: 'Test Description',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: LinkPreviewBuilder(
              urlPreviewPresentation: urlPreviewPresentation,
            ),
          ),
        ),
      );

      expect(find.byKey(LinkPreviewBuilder.imageDefaultKey), findsOneWidget);

      final paddingTitleFind = find.byKey(LinkPreviewBuilder.paddingTitleKey);
      final paddingSubtitleFind = find.byKey(
        LinkPreviewBuilder.paddingSubtitleKey,
      );

      final Padding paddingTitleWidget = tester.widget(paddingTitleFind);
      final Padding paddingSubtitleWidget = tester.widget(paddingSubtitleFind);

      expect(
        paddingTitleWidget.padding,
        TwakeLinkPreviewItemStyle.paddingTitle,
      );

      expect(
        paddingSubtitleWidget.padding,
        TwakeLinkPreviewItemStyle.paddingSubtitle,
      );

      final Text titleTextWidget = tester.widget(
        find.byKey(LinkPreviewBuilder.titleKey),
      );
      final Text subtitleTextWidget = tester.widget(
        find.byKey(LinkPreviewBuilder.subtitleKey),
      );

      expect(titleTextWidget.data, urlPreviewPresentation.title);
      expect(subtitleTextWidget.data, urlPreviewPresentation.description);

      expect(find.byType(MxcImage), findsNothing);
    });

    testWidgets('GIVEN an image uri\n'
        'AND an image width is null\n'
        'AND only title and description\n'
        'THEN not display MxcImage widget', (WidgetTester tester) async {
      final urlPreviewPresentation = UrlPreviewPresentation(
        title: 'Test Title',
        description: 'Test Description',
        imageUri: Uri.parse('https://test.com'),
        imageHeight: 123,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: LinkPreviewBuilder(
              urlPreviewPresentation: urlPreviewPresentation,
            ),
          ),
        ),
      );

      expect(find.byKey(LinkPreviewBuilder.imageDefaultKey), findsOneWidget);
      expect(find.byType(MxcImage), findsNothing);
    });

    testWidgets('GIVEN an image response\n'
        'AND an image height is null\n'
        'AND only title and description\n'
        'THEN not display MxcImage widget', (WidgetTester tester) async {
      final urlPreviewPresentation = UrlPreviewPresentation(
        title: 'Test Title',
        description: 'Test Description',
        imageUri: Uri.parse('https://test.com'),
        imageWidth: 123,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: LinkPreviewBuilder(
              urlPreviewPresentation: urlPreviewPresentation,
            ),
          ),
        ),
      );

      expect(find.byKey(LinkPreviewBuilder.imageDefaultKey), findsOneWidget);
      expect(find.byType(MxcImage), findsNothing);
    });

    testWidgets('GIVEN an image response\n'
        'AND an image height and width are not null\n'
        'AND only title and description\n'
        'THEN display MxcImage widget', (WidgetTester tester) async {
      final urlPreviewPresentation = UrlPreviewPresentation(
        title: 'Test Title',
        description: 'Test Description',
        imageUri: Uri.parse('https://test.com'),
        imageWidth: 123,
        imageHeight: 201,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: LinkPreviewBuilder(
              urlPreviewPresentation: urlPreviewPresentation,
            ),
          ),
        ),
      );

      final clipRRectMxcImage = find.byKey(LinkPreviewBuilder.thumbnailClipKey);

      expect(clipRRectMxcImage, findsOneWidget);

      final ClipRRect clipRRectWidget = tester.widget(clipRRectMxcImage);

      expect(
        clipRRectWidget.borderRadius,
        equals(
          const BorderRadius.vertical(
            top: Radius.circular(TwakeLinkPreviewItemStyle.radiusBorder),
            bottom: Radius.circular(TwakeLinkPreviewItemStyle.radiusBorder),
          ),
        ),
      );

      final mxcImageFinder = find.byKey(LinkPreviewBuilder.mxcImageKey);

      expect(mxcImageFinder, findsOneWidget);

      final MxcImage mxcImage = tester.widget(mxcImageFinder);

      expect(mxcImage.uri, urlPreviewPresentation.imageUri);
      expect(mxcImage.fit, BoxFit.cover);
      expect(mxcImage.isThumbnail, false);
    });
  });

  group('[WIDGET TEST] - TwakeLinkPreviewItem ownMessage color\n', () {
    for (final brightness in Brightness.values) {
      testWidgets('GIVEN ownMessage is true\n'
          'THEN container uses primaryContainer color (${brightness.name})', (
        WidgetTester tester,
      ) async {
        final theme = await appThemeOf(tester, brightness);
        await tester.pumpWidget(
          _withRepository(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: TwakeLinkPreviewItem(
                  key: TwakeLinkPreview.twakeLinkPreviewItemKey,
                  ownMessage: true,
                  previewLink: 'https://test.com',
                ),
              ),
            ),
          ),
        );

        await tester.pump();

        final bodyFinder = find.byKey(TwakeLinkPreviewItem.linkPreviewBodyKey);

        expect(bodyFinder, findsOneWidget);

        final Container body = tester.widget(bodyFinder);
        final ShapeDecoration decoration = body.decoration! as ShapeDecoration;

        expect(decoration.color, theme.colorScheme.primaryContainer);

        expect(decoration.shape, isNotNull);

        final RoundedRectangleBorder shape =
            decoration.shape as RoundedRectangleBorder;

        expect(
          shape.borderRadius,
          BorderRadius.circular(TwakeLinkPreviewItemStyle.radiusBorder),
        );
      });

      testWidgets('GIVEN ownMessage is false\n'
          'THEN container uses the selected-action tint (${brightness.name})', (
        WidgetTester tester,
      ) async {
        final theme = await appThemeOf(tester, brightness);
        await tester.pumpWidget(
          _withRepository(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: TwakeLinkPreviewItem(
                  key: TwakeLinkPreview.twakeLinkPreviewItemKey,
                  ownMessage: false,
                  previewLink: 'https://test.com',
                ),
              ),
            ),
          ),
        );

        await tester.pump();

        final bodyFinder = find.byKey(TwakeLinkPreviewItem.linkPreviewBodyKey);

        expect(bodyFinder, findsOneWidget);

        final Container body = tester.widget(bodyFinder);
        final ShapeDecoration decoration = body.decoration! as ShapeDecoration;

        expect(
          decoration.color,
          (brightness == Brightness.dark
                  ? TwakeUiColors.dark
                  : TwakeUiColors.light)
              .action
              .selected,
        );
      });
    }
  });
}
