import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/repository/spaces/space_repository.provider.dart';
import 'package:twake_chat/domain/spaces/space_models.dart';
import 'package:twake_chat/pages/space_home/space_home.dart';

import '../../utils/pump_localized.dart';
import '../../utils/rendered_text.dart';
import 'space_home_test.mocks.dart';

const _spaceId = '!s';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final repository = MockSpaceRepository();
  when(repository.getSpace(_spaceId)).thenReturn(
    const SpaceSummary(
      id: _spaceId,
      name: 'Team',
      memberCount: 2,
      isPublic: false,
      canInvite: true,
      canAddChildren: true,
    ),
  );
  when(repository.watchRoomChanges()).thenAnswer((_) => const Stream.empty());
  when(repository.getRoomListEntries()).thenReturn(const []);
  when(repository.getSpaceChildren(_spaceId)).thenAnswer((_) async => const []);
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [spaceRepositoryProvider.overrideWithValue(repository)],
  );
  await pumpLocalized(
    tester,
    container,
    SpaceHome(roomId: _spaceId, onShowInfo: () {}),
  );
  await tester.pump();
  await tester.pump();
}

Finder _inBar(WidgetTester tester, String text) => find.descendant(
  of: find.byWidget(tester.widget<Scaffold>(find.byType(Scaffold)).appBar!),
  matching: find.text(text),
);

void main() {
  group('SpaceHome bar at a large text size', () {
    testWidgets('whenTextScaleIsTwo_theBarTitleIsRenderedTwiceItsSize', (
      tester,
    ) async {
      await _pump(tester);

      expect(tester.renderedTenUnits(_inBar(tester, 'Team')), 20);
      expect(tester.renderedTenUnits(_inBar(tester, '2 members')), 20);
    });

    testWidgets('whenTextScaleIsTwo_theBarTextStaysInsideTheBar', (
      tester,
    ) async {
      await _pump(tester);

      final bar = tester.getRect(
        find
            .ancestor(
              of: _inBar(tester, 'Team'),
              matching: find.byType(Material),
            )
            .first,
      );
      final title = tester.getRect(_inBar(tester, 'Team'));
      final count = tester.getRect(_inBar(tester, '2 members'));
      expect(title.top, greaterThanOrEqualTo(bar.top));
      expect(count.bottom, lessThanOrEqualTo(bar.bottom));
      expect(tester.takeException(), isNull);
    });
  });
}
