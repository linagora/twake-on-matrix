import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/event/twake_inapp_event_types.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/layouts/adaptive_layout/adaptive_scaffold_primary_navigation.dart';

const _me = '@alice:example.org';

class _FakeClient extends Fake implements Client {
  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();

  @override
  String? get userID => _me;
}

Future<_FakeClient> _pumpNavigation(WidgetTester tester) async {
  final client = _FakeClient();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        matrixClientProvider.overrideWithValue(client),
        activeMatrixClientProvider.overrideWithValue(client),
        matrixUserProfileProvider(_me).overrideWith(
          (ref) async => const MatrixUserProfile(
            matrixId: _me,
            displayName: 'Alice Martin',
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const Scaffold(
          body: AdaptiveScaffoldPrimaryNavigation(
            getNavigationRailDestinations: [
              NavigationRailDestination(
                icon: Icon(Icons.chat),
                label: Text('Chats'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.person),
                label: Text('Contacts'),
              ),
            ],
            selectedIndex: 0,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return client;
}

Avatar _avatar(WidgetTester tester) => tester.widget(find.byType(Avatar));

void main() {
  group('account avatar in the primary navigation', () {
    testWidgets('shows the profile of the active account from the provider', (
      tester,
    ) async {
      await _pumpNavigation(tester);

      expect(_avatar(tester).name, 'Alice Martin');
      expect(
        find.descendant(of: find.byType(Avatar), matching: find.text('AM')),
        findsOneWidget,
      );
    });

    testWidgets('takes the new avatar after an avatar upload event', (
      tester,
    ) async {
      final client = await _pumpNavigation(tester);

      client.onAccountData.add(
        BasicEvent(
          type: TwakeInappEventTypes.uploadAvatarEvent,
          content: {
            'user_id': _me,
            'avatar_url': 'mxc://example.org/new',
            'display_name': 'Alice Martin',
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(_avatar(tester).mxContent, Uri.parse('mxc://example.org/new'));
    });
  });
}
