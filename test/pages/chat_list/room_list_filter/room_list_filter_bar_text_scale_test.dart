import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/spaces/folders.dart';
import 'package:twake_chat/pages/chat_list/room_list_filter/room_list_filter_bar.dart';
import 'package:twake_chat/providers/room_list/folders_controller.dart';

import '../../../providers/fake_active_account.dart';
import '../../../utils/pump_localized.dart';
import '../../../utils/rendered_text.dart';

Future<void> _pump(WidgetTester tester, List<Folder> folders) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ...activeAccountOverrides(null),
      roomListFoldersProvider.overrideWithValue(folders),
    ],
  );
  await pumpLocalized(
    tester,
    container,
    const MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(2)),
      child: Scaffold(body: RoomListFilterBar()),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  group('RoomListFilterBar at a large text size', () {
    testWidgets('whenTextScaleIsTwo_aTenUnitLabelIsRenderedTwenty', (
      tester,
    ) async {
      await _pump(tester, const [Folder.user('Work')]);

      expect(tester.renderedTenUnits(find.text('All')), 20);
      expect(tester.renderedTenUnits(find.text('Work')), 20);
    });

    testWidgets('whenTextScaleIsTwo_aLongFolderNameIsShownInFull', (
      tester,
    ) async {
      await _pump(tester, const [Folder.user('Quarterly planning review')]);
      await tester.ensureVisible(find.text('Quarterly planning review'));
      await tester.pump();

      expect(
        tester.isFullyShown(find.text('Quarterly planning review')),
        isTrue,
      );
    });

    testWidgets('whenTextScaleIsTwo_everyFolderCanBeReachedAndSelected', (
      tester,
    ) async {
      await _pump(tester, [
        for (var i = 0; i < 8; i++) Folder.user('Folder $i'),
      ]);

      await tester.scrollUntilVisible(
        find.text('Folder 7'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Folder 7'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
    });

    testWidgets('whenTextScaleIsTwo_aFolderKeepsAFortyEightPointTarget', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, const [Folder.user('Work')]);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
    });
  });
}
