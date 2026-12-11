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
import 'package:twake_chat/presentation/widget_keys/navigation_keys.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

import '../../utils/app_theme.dart';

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
  Brightness brightness = Brightness.light,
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
  final theme = await appThemeOf(tester, brightness);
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
        theme: theme,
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

  final addContact = find.byIcon(Icons.person_add_alt);
  final avatar = find.byKey(NavigationKeys.accountAvatar.key);

  testWidgets('on a phone, the account avatar leads the header and opens '
      'the settings', (tester) async {
    final taps = <String>[];
    await _pump(tester, width: 400, onOpenSettings: () => taps.add('settings'));

    expect(
      find.descendant(of: avatar, matching: find.text('AM')),
      findsOneWidget,
    );
    expect(
      tester.getCenter(avatar).dx,
      lessThan(tester.getCenter(find.text('Contacts')).dx),
    );

    await tester.tap(avatar);

    expect(taps, ['settings']);
  });

  testWidgets('not on desktop, where the rail has Settings', (tester) async {
    await _pump(tester, width: 1300, onOpenSettings: () {});

    expect(avatar, findsNothing);
  });

  for (final (mode, brightness, tokens) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    testWidgets('on a phone in $mode mode, adding a contact is an icon in the '
        'text colour, in a capsule', (tester) async {
      await _pump(tester, width: 400, brightness: brightness);

      expect(
        find.ancestor(of: addContact, matching: find.byType(FloatingCapsule)),
        findsOneWidget,
      );
      expect(find.byTooltip('New contact'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(of: addContact, matching: find.byType(IconButton)),
            )
            .color,
        tokens.text.primary,
      );
    });
  }

  testWidgets('on a phone, no divider sits under the search', (tester) async {
    await _pump(tester, width: 400);

    expect(find.byType(Divider), findsNothing);
  });

  for (final (mode, brightness, tokens) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    testWidgets('on a wide screen in $mode mode, the header is that of main: '
        'a bare primary icon to add a contact and no divider', (tester) async {
      await _pump(tester, width: 1300, brightness: brightness);

      expect(find.byType(FloatingCapsule), findsNothing);
      expect(tester.widget<Icon>(addContact).color, tokens.primary.main);
      expect(find.byType(Divider), findsNothing);
    });
  }
}
