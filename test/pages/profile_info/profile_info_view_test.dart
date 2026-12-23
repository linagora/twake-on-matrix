import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/profile_info/profile_info_page.dart';
import 'package:twake_chat/pages/profile_info/profile_info_view.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

class _Page extends Fake implements ProfileInfoPageState {
  @override
  User? get user => null;

  @override
  ProfileInfoPage get widget =>
      const ProfileInfoPage(roomId: '!r:example.org', userId: '@a:example.org');

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) => '_Page';
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(GetIt.instance.reset);

  testWidgets('the back button has a name', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: ProfileInfoView(_Page()),
        ),
      ),
    );
    await tester.pump();

    final back = tester.getSemantics(find.byIcon(Icons.arrow_back_ios));
    expect(back, containsSemantics(isButton: true, hasTapAction: true));
    expect(back.label, isNotEmpty);
    handle.dispose();
  });
}
