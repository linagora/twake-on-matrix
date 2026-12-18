import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile.dart';
import 'package:twake_chat/presentation/enum/settings/settings_profile_enum.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_controller.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_state.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_view.dart';
import 'package:twake_chat/presentation/extensions/value_notifier_custom.dart';
import 'package:twake_chat/presentation/model/pick_avatar_state.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../providers/fake_active_account.dart';
import '../../../utils/accessible_name.dart';

class _Client extends Fake implements Client {
  @override
  String? get userID => '@me:example.com';
}

class _Profile extends SettingsProfileController {
  @override
  Future<SettingsProfileState> build() async => const SettingsProfileState(
    profile: AccountProfile(userId: '@me:example.com'),
  );
}

class _Screen extends Fake implements SettingsProfileScreenState {
  _Screen(this.animationController);

  @override
  final AnimationController animationController;

  @override
  final isEditedProfileNotifier = ValueNotifier(false);

  @override
  final pickAvatarUIState = ValueNotifierCustom<Either<Failure, Success>>(
    Right(GetAvatarInitialUIState()),
  );

  @override
  final isExpandedAvatar = ValueNotifier(false);

  @override
  final menuController = MenuController();

  @override
  List<Widget> listContextMenuBuilder(
    BuildContext context, {
    required bool hasAvatar,
  }) => const [];

  @override
  List<SettingsProfileEnum> get getListProfileMobile => const [];

  @override
  void onTapAvatarInMobile() {}

  @override
  void handleAvatarInfoTap() {}

  @override
  void updateMatrixFile(MatrixFile file) {}

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_Screen';
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(560, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final animation = AnimationController(vsync: tester);
  addTearDown(animation.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...activeAccountOverrides(_Client()),
        settingsProfileControllerProvider.overrideWith(_Profile.new),
        settingsProfileAccountsProvider.overrideWith((ref) async => null),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: SettingsProfileView(
          controller: _Screen(animation),
          capabilities: null,
          userInfo: null,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GetIt.instance.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    PlatformInfos.isTestingForAndroid = true;
  });
  tearDownAll(() {
    PlatformInfos.isTestingForAndroid = false;
    GetIt.instance.reset();
  });

  testWidgets('the way back is a button named "Back"', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final back = byAccessibleName('Back');
    expect(back, findsOneWidget);
    expect(isActivatableButton(back.evaluate().single), isTrue);
    handle.dispose();
  });

  testWidgets('the QR action is a button named "Show profile QR code"', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final qr = byAccessibleName('Show profile QR code');
    expect(qr, findsOneWidget);
    expect(isActivatableButton(qr.evaluate().single), isTrue);
    handle.dispose();
  });
}
