import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart' hide Visibility;
import 'package:twake_chat/data/repository/user_info_repository.provider.dart';
import 'package:twake_chat/domain/model/user_info/user_info_visibility.dart';
import 'package:twake_chat/domain/user_info/exceptions/user_info_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_contacts_visibility/settings_contacts_visibility.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_contacts_visibility/settings_contacts_visibility_controller.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_contacts_visibility/settings_contacts_visibility_enum.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_contacts_visibility/settings_contacts_visibility_state.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/user_info/fake_user_info_repository.dart';
import '../../../providers/fake_active_account.dart';

class _FakeClient extends Fake implements Client {
  @override
  String? get userID => '@me:server';
}

const _loaded = SettingsContactsVisibilityState(
  visibility: SettingsContactsVisibilityEnum.public,
  visibleFields: [VisibleEnum.email],
);

class _FakeController extends SettingsContactsVisibilityController {
  _FakeController({
    this.failUpdate = false,
    Completer<SettingsContactsVisibilityState>? pendingLoad,
    this.onSelect,
  }) : _pendingLoad = pendingLoad;

  final bool failUpdate;
  Completer<SettingsContactsVisibilityState>? _pendingLoad;
  final Future<void> Function(_FakeController controller)? onSelect;
  final List<SettingsContactsVisibilityEnum> selected = [];
  final List<(VisibleEnum, bool)> fieldChanges = [];

  @override
  Future<SettingsContactsVisibilityState> build() async =>
      _pendingLoad?.future ?? _loaded;

  @override
  Future<void> selectVisibility(SettingsContactsVisibilityEnum option) async {
    selected.add(option);
    await onSelect?.call(this);
    if (failUpdate) throw UpdateUserInfoVisibilityException(Exception('mock'));
  }

  @override
  Future<void> setVisibleField(
    VisibleEnum field, {
    required bool visible,
  }) async {
    fieldChanges.add((field, visible));
    if (failUpdate) throw UpdateUserInfoVisibilityException(Exception('mock'));
  }

  void reloadWith(Completer<SettingsContactsVisibilityState> load) {
    _pendingLoad = load;
    ref.invalidateSelf();
  }
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(GetIt.instance.reset);

  ProviderContainer withController(_FakeController controller) =>
      ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          settingsContactsVisibilityControllerProvider.overrideWith(
            () => controller,
          ),
        ],
      );

  Future<void> pumpScreen(WidgetTester tester, ProviderContainer container) =>
      tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: const SettingsContactsVisibility(),
          ),
        ),
      );

  Finder option(SettingsContactsVisibilityEnum option) =>
      find.byKey(Key('visibility_option_${option.name}'));

  final loadingDialog = find.text('Loading...');

  Future<void> pumpDialogTransition(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 1));

  testWidgets('shows the loading dialog until the visibility is loaded', (
    tester,
  ) async {
    final load = Completer<SettingsContactsVisibilityState>();
    await pumpScreen(
      tester,
      withController(_FakeController(pendingLoad: load)),
    );
    await pumpDialogTransition(tester);

    expect(loadingDialog, findsOneWidget);

    load.complete(_loaded);
    await tester.pumpAndSettle();

    expect(loadingDialog, findsNothing);
    expect(
      find.byKey(const Key('visibility_option_selected_public')),
      findsOneWidget,
    );
  });

  testWidgets('a failed load shows a snackbar and closes the dialog', (
    tester,
  ) async {
    final load = Completer<SettingsContactsVisibilityState>();
    await pumpScreen(
      tester,
      withController(_FakeController(pendingLoad: load)),
    );
    await pumpDialogTransition(tester);

    load.completeError(GetUserInfoVisibilityException(Exception('mock')));
    await tester.pumpAndSettle();

    expect(loadingDialog, findsNothing);
    expect(find.text('Failed to get contacts visibility'), findsOneWidget);
  });

  testWidgets('a reload during an update shows a single loading dialog', (
    tester,
  ) async {
    final update = Completer<void>();
    final reload = Completer<SettingsContactsVisibilityState>();
    final controller = _FakeController(
      onSelect: (controller) {
        controller.reloadWith(reload);
        return update.future;
      },
    );
    await pumpScreen(tester, withController(controller));
    await tester.pumpAndSettle();

    await tester.tap(option(SettingsContactsVisibilityEnum.private));
    await pumpDialogTransition(tester);

    expect(loadingDialog, findsOneWidget);

    reload.complete(_loaded);
    await pumpDialogTransition(tester);

    expect(loadingDialog, findsOneWidget);

    update.complete();
    await tester.pumpAndSettle();

    expect(loadingDialog, findsNothing);
    expect(option(SettingsContactsVisibilityEnum.private), findsOneWidget);
  });

  testWidgets('tapping the selected option sends no update', (tester) async {
    final controller = _FakeController();
    await pumpScreen(tester, withController(controller));
    await tester.pumpAndSettle();

    await tester.tap(option(SettingsContactsVisibilityEnum.public));
    await tester.pumpAndSettle();

    expect(controller.selected, isEmpty);
  });

  testWidgets('a failed update shows a snackbar and closes the dialog', (
    tester,
  ) async {
    final controller = _FakeController(failUpdate: true);
    await pumpScreen(tester, withController(controller));
    await tester.pumpAndSettle();

    await tester.tap(option(SettingsContactsVisibilityEnum.private));
    await tester.pumpAndSettle();

    expect(controller.selected, [SettingsContactsVisibilityEnum.private]);
    expect(find.text('Failed to change contacts visibility'), findsOneWidget);
    expect(find.text('Loading...'), findsNothing);
    expect(
      find.byKey(const Key('visibility_option_selected_public')),
      findsOneWidget,
    );
  });

  testWidgets('a failed field update shows a snackbar and closes the dialog', (
    tester,
  ) async {
    final controller = _FakeController(failUpdate: true);
    await pumpScreen(tester, withController(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('visible_field_option_phone')));
    await tester.pumpAndSettle();

    expect(controller.fieldChanges, [(VisibleEnum.phone, true)]);
    expect(find.text('Failed to change contacts visibility'), findsOneWidget);
    expect(loadingDialog, findsNothing);
  });

  testWidgets('Retry on a failed update sends the same update again', (
    tester,
  ) async {
    final controller = _FakeController(failUpdate: true);
    await pumpScreen(tester, withController(controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('visible_field_option_phone')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(controller.fieldChanges, [
      (VisibleEnum.phone, true),
      (VisibleEnum.phone, true),
    ]);
    expect(find.text('Failed to change contacts visibility'), findsOneWidget);
  });

  testWidgets('Retry on a failed field update keeps the value asked for', (
    tester,
  ) async {
    final controller = _FakeController(failUpdate: true);
    await pumpScreen(tester, withController(controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('visible_field_option_phone')));
    await tester.pumpAndSettle();
    controller.state = const AsyncData(
      SettingsContactsVisibilityState(
        visibility: SettingsContactsVisibilityEnum.public,
        visibleFields: [VisibleEnum.email, VisibleEnum.phone],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(controller.fieldChanges.last, (VisibleEnum.phone, true));
  });

  testWidgets('selecting an option with the real controller sends the update', (
    tester,
  ) async {
    final repository = FakeUserInfoRepository(
      visibility: UserInfoVisibility(
        visibility: 'public',
        visibleFields: [VisibleEnum.email],
      ),
    );
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        userInfoRepositoryProvider.overrideWithValue(repository),
        ...activeAccountOverridesFollowing(),
      ],
    );
    container.read(fakeActiveAccountProvider.notifier).set(_FakeClient());
    await pumpScreen(tester, container);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('visibility_option_selected_public')),
      findsOneWidget,
    );

    await tester.tap(option(SettingsContactsVisibilityEnum.private));
    await tester.pumpAndSettle();

    expect(repository.updateCalls.single.$2.visibility, 'private');
    expect(
      find.byKey(const Key('visibility_option_selected_private')),
      findsOneWidget,
    );
    expect(loadingDialog, findsNothing);
  });
}
