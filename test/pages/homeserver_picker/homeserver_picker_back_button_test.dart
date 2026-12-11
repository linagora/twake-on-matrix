import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/homeserver_picker/homeserver_picker.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../providers/fake_login_sessions.dart';

/// The tests run on a desktop host: what they check is the desktop layout.
void main() {
  final sessions = FakeLoginSessions();

  setUp(() => getIt.registerSingleton(ResponsiveUtils()));

  tearDown(() async {
    sessions.discards = 0;
    await GetIt.I.reset();
  });

  const picker = HomeserverPicker(
    arg: HomeserverPickerArg(type: HomeserverPickerType.singleAccount),
  );

  Future<void> pumpApp(WidgetTester tester, Widget home) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [loginSessionsProvider.overrideWithValue(sessions)],
        child: MaterialApp(
          home: home,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: L10n.localizationsDelegates,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the picker opened over the welcome screen has a back button', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => picker)),
          child: const Text('welcome'),
        ),
      ),
    );

    await tester.tap(find.text('welcome'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.arrow_back_ios), findsOneWidget);
  });

  testWidgets('the picker that is the first page has no back button', (
    tester,
  ) async {
    await pumpApp(tester, picker);

    expect(find.byIcon(Icons.arrow_back_ios), findsNothing);
  });
}
