import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/local/personalization/display_preferences_repository.provider.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';

import '../../domain/analytics/support/analytics_fakes.dart';
import 'fake_display_preferences_repository.dart';
import '../fake_active_account.dart';

void main() {
  late RecordingTracker tracker;
  late ProviderContainer container;
  late DisplayPreferencesController controller;

  setUp(() async {
    tracker = RecordingTracker();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        ...activeAccountOverrides(null),
        displayPreferencesRepositoryProvider.overrideWithValue(
          FakeDisplayPreferencesRepository(),
        ),
        analyticsTrackerProvider.overrideWithValue(tracker),
      ],
    );
    await container.read(displayPreferencesControllerProvider.future);
    controller = container.read(displayPreferencesControllerProvider.notifier);
  });

  void expectChange(String setting, String value) {
    expect(tracker.tracked, hasLength(1));
    expect(tracker.tracked.single.name, 'display_setting_changed');
    expect(tracker.tracked.single.properties, {
      'setting': setting,
      'value': value,
    });
  }

  test('choosing the search at the top reports search_style collapsing', () {
    controller.setSearchStyle(ChatListSearchStyle.collapsing);

    expectChange('search_style', 'collapsing');
  });

  test('density', () {
    controller.setDensity(ChatListDensity.compact);
    expectChange('density', 'compact');
  });

  test('room order', () {
    controller.setRoomOrder(RoomOrder.sections);
    expectChange('room_order', 'sections');
  });

  test('seen style', () {
    controller.setSeenStyle(SeenStyle.avatars);
    expectChange('seen_style', 'avatars');
  });

  test('composer style', () {
    controller.setComposerStyle(ComposerStyle.compact);
    expectChange('composer_style', 'compact');
  });

  test('bubble align uses the value of the web', () {
    controller.setBubbleAlign(BubbleAlign.left);
    expectChange('bubble_align', 'left');
    tracker.tracked.clear();
    controller.setBubbleAlign(BubbleAlign.ownRight);
    expectChange('bubble_align', 'own-right');
  });

  test('text size medium is reported as normal', () {
    controller.setTextSize(TextSize.medium);
    expect(tracker.tracked, isEmpty);
    controller.setTextSize(TextSize.large);
    tracker.tracked.clear();
    controller.setTextSize(TextSize.medium);
    expectChange('text_size', 'normal');
  });

  test('high contrast uses the value of the web', () {
    controller.setHighContrast(true);
    expectChange('high_contrast', 'true');
  });

  test('choosing what is already chosen reports nothing', () {
    controller.setSearchStyle(ChatListSearchStyle.bottomBar);

    expect(tracker.tracked, isEmpty);
  });

  test('a report holds no more than the setting and its value', () {
    controller.setSearchStyle(ChatListSearchStyle.collapsing);

    expect(tracker.tracked.single.properties.keys, ['setting', 'value']);
  });

  group('a choice made while the analytics service is still loading', () {
    Future<List<String>> sentAfterLoading({required bool granted}) async {
      final sender = FakeSender();
      final loading = Completer<void>();
      final service = AnalyticsService(
        consent: FakeConsentStore(
          AnalyticsConsent(granted: granted, at: DateTime.utc(2026, 12, 10)),
        ),
        device: FakeDeviceStore(),
        sender: sender,
      );
      final late = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          ...activeAccountOverrides(null),
          displayPreferencesRepositoryProvider.overrideWithValue(
            FakeDisplayPreferencesRepository(),
          ),
          analyticsServiceProvider.overrideWith((ref) async {
            await loading.future;
            await service.start();
            return service;
          }),
        ],
      );
      await late.read(displayPreferencesControllerProvider.future);
      late
          .read(displayPreferencesControllerProvider.notifier)
          .setSearchStyle(ChatListSearchStyle.collapsing);

      loading.complete();
      await late.read(analyticsServiceProvider.future);
      await pumpEventQueue();
      await service.flush();
      return [
        for (final b in sender.batches)
          for (final e in b) e.name,
      ];
    }

    test('with a stored yes it is tracked once the service is ready', () async {
      expect(await sentAfterLoading(granted: true), [
        'display_setting_changed',
      ]);
    });

    test('with no consent nothing is sent', () async {
      expect(await sentAfterLoading(granted: false), isEmpty);
    });
  });
}
