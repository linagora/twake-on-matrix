import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/homeserver_picker/homeserver_picker.dart';
import 'package:twake_chat/pages/homeserver_picker/homeserver_state.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../providers/fake_login_sessions.dart';

void main() {
  late int loginClientCalls;

  setUp(() {
    loginClientCalls = 0;
    getIt.registerSingleton(ResponsiveUtils());
  });

  tearDown(() async => GetIt.I.reset());

  for (final typed in ['', '   ', 'matrix.linagora.comريتا']) {
    testWidgets('continuing with the server field holding "$typed" says the '
        'server name is wrong and contacts no server', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final sessions = FakeLoginSessions(
        loginClient: () async {
          loginClientCalls++;
          throw Exception('offline');
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [loginSessionsProvider.overrideWithValue(sessions)],
          child: MaterialApp(
            home: const HomeserverPicker(
              arg: HomeserverPickerArg(
                type: HomeserverPickerType.singleAccount,
              ),
            ),
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
          ),
        ),
      );
      await tester.pump();
      final controller = tester.state<HomeserverPickerController>(
        find.byType(HomeserverPicker),
      );
      controller.homeserverController.text = typed;

      controller.loginButtonPressed();
      await tester.pump(const Duration(seconds: 1));

      expect(controller.state, HomeserverState.wrongServerName);
      expect(loginClientCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }
}
