import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_appbar.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../utils/accessible_name.dart';

class _FakeClient extends Fake implements Client {
  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();
}

const _me = '@alice:example.org';

/// The header of Contacts: the header of every page on a phone (D42), with
/// adding a contact in a capsule; on a wide screen the header of main,
/// unchanged.
Future<void> _pump(
  WidgetTester tester, {
  required double width,
  VoidCallback? onOpenSettings,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final searchMode = ValueNotifier(false);
  addTearDown(searchMode.dispose);
  final focus = FocusNode();
  addTearDown(focus.dispose);
  final text = TextEditingController();
  addTearDown(text.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWithValue(_FakeClient()),
        activeUserIdProvider.overrideWithValue(_me),
        matrixUserProfileProvider(_me).overrideWith(
          (ref) async =>
              const MatrixUserProfile(matrixId: _me, displayName: 'Alice M'),
        ),
        personPresenceProvider(_me).overrideWith((ref) => Stream.value(null)),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: ContactsAppBar(
            isSearchModeNotifier: searchMode,
            searchFocusNode: focus,
            textEditingController: text,
            onOpenSettings: onOpenSettings,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  for (final (layout, width) in [('phone', 400.0), ('wide screen', 1300.0)]) {
    testWidgets('on a $layout, adding a contact is a named button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, width: width);

      final add = byAccessibleName('New contact');
      expect(add, findsOneWidget);
      expect(isActivatableButton(add.evaluate().single), isTrue);
      handle.dispose();
    });

    testWidgets('on a $layout, the add-contact button passes the labeled tap '
        'target guideline', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, width: width);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }
}
