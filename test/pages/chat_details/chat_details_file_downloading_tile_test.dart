import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/files/chat_details_files_row/chat_details_file_download_tile.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/files/chat_details_files_row/chat_details_file_downloading_tile.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/files/chat_details_files_row/chat_details_file_row_body.dart';
import 'package:twake_chat/presentation/model/chat/downloading_state_presentation_model.dart';

void main() {
  Future<void> pumpTile(WidgetTester tester, double textScale) async {
    tester.view.physicalSize = const Size(375, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final state = ValueNotifier<DownloadPresentationState>(
      const DownloadingPresentationState(receive: 100, total: 1000),
    );
    addTearDown(state.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: Scaffold(
          body: ChatDetailsDownloadingFileTile(
            onTap: () {},
            filename: 'quarterly-report-final-version.pdf',
            mimeType: 'application/pdf',
            fileType: 'pdf',
            sizeString: '1 MB',
            downloadFileStateNotifier: state,
          ),
        ),
      ),
    );
  }

  for (final scale in [1.0, 1.15, 2.3]) {
    testWidgets('a downloading file fits its name and progress at a text '
        'scale of $scale', (tester) async {
      await pumpTile(tester, scale);

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a downloading tile grows with a large text size', (
    tester,
  ) async {
    await pumpTile(tester, 2.3);

    expect(
      tester.getSize(find.byType(ChatDetailsDownloadingFileTile)).height,
      greaterThan(56),
    );
  });

  testWidgets('a file to download lays out in the list of the Files tab', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: Scaffold(
          body: ListView(
            children: [
              ChatDetailsDownloadFileTile(
                onTap: () {},
                trailingIcon: Icons.download_outlined,
                iconColor: Colors.black,
                filename: 'quarterly-report.pdf',
                mimeType: 'application/pdf',
                fileType: 'pdf',
                sizeString: '1 MB',
                sentDate: DateTime(2026, 12, 4),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('quarterly-report.pdf'), findsOneWidget);
  });

  testWidgets('a file row body fits two lines at a text scale of 2.3', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: const Scaffold(
          body: ChatDetailsFileRowBody(
            trailingIcon: Icons.download,
            iconColor: Colors.black,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [Text('quarterly-report.pdf'), Text('1 MB · PDF')],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
