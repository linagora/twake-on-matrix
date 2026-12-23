import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/repository/spaces/space_repository.provider.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/domain/spaces/space_models.dart';
import 'package:twake_chat/pages/space_home/space_home.dart';
import 'package:twake_chat/widgets/text_size/chosen_text_size.dart';

import '../../providers/fake_active_account.dart';
import '../../utils/pump_localized.dart';
import '../../utils/rendered_text.dart';
import 'space_home_test.mocks.dart';

const _spaceId = '!s';

Future<void> _pump(
  WidgetTester tester, {
  double systemScale = 2,
  TextSize textSize = TextSize.medium,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  SharedPreferences.setMockInitialValues({SettingKeys.textSize: textSize.name});
  tester.platformDispatcher.textScaleFactorTestValue = systemScale;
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
    overrides: [
      ...activeAccountOverrides(null),
      spaceRepositoryProvider.overrideWithValue(repository),
    ],
  );
  await pumpLocalized(
    tester,
    container,
    ChosenTextSize(
      child: SpaceHome(roomId: _spaceId, onShowInfo: () {}),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

double _barHeight(WidgetTester tester) => tester
    .getSize(
      find.byWidget(tester.widget<Scaffold>(find.byType(Scaffold)).appBar!),
    )
    .height;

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

  group('SpaceHome bar and the in-app text size', () {
    testWidgets(
      'a large in-app text size makes the bar taller, with the system '
      'size unchanged',
      (tester) async {
        await _pump(tester, systemScale: 1, textSize: TextSize.large);

        expect(tester.renderedTenUnits(_inBar(tester, 'Team')), 11.5);
        expect(_barHeight(tester), moreOrLessEquals(56 * 1.15));
      },
    );

    testWidgets(
      'the in-app text size adds to the system one in the bar height',
      (tester) async {
        await _pump(tester, textSize: TextSize.large);

        expect(_barHeight(tester), moreOrLessEquals(56 * 2 * 1.15));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
