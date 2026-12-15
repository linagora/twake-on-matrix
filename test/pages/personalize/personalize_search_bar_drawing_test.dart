import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/personalization/personalize_step.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/personalize/personalize_drawings.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/layouts/enum/adaptive_destinations_enum.dart';
import '../../providers/fake_active_account.dart';

// The drawing of the « search bar » step must look like the real phone chat
// list (FloatingNavigationBar): a floating capsule of tabs and, for the
// bottom bar, a round search button at its end that opens into a field; for
// « collapsing », a thin field at the top of the list and no search button.
// The parts of the drawing are reached through these keys only.

const _tabs = ValueKey<String>('personalize-mini-tabs');
const _searchButton = ValueKey<String>('personalize-mini-search-button');
const _fieldTop = ValueKey<String>('personalize-mini-search-field-top');
const _fieldBottom = ValueKey<String>('personalize-mini-search-field-bottom');

const _bottomBarCard = ValueKey<String>('option-search-bar-bottomBar');
const _collapsingCard = ValueKey<String>('option-search-bar-collapsing');

const _phone = Size(390, 1600);

/// [child] in the app's theme and localizations on a phone, with the search
/// [style] stored, and animations off when [disableAnimations].
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  String? style,
  bool disableAnimations = false,
}) async {
  SharedPreferences.setMockInitialValues({
    if (style != null) SettingKeys.searchStyle: style,
  });
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: activeAccountOverrides(null),
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: disableAnimations),
          child: page!,
        ),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await _settle(tester);
}

/// Lets the storage answer. Not `pumpAndSettle`: the drawing animates for
/// ever.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Lets [duration] pass, frame by frame.
Future<void> _wait(WidgetTester tester, Duration duration) async {
  const frame = Duration(milliseconds: 50);
  for (var t = Duration.zero; t < duration; t += frame) {
    await tester.pump(frame);
  }
}

/// [key] inside [card].
Finder _in(Key card, Key key) =>
    find.descendant(of: find.byKey(card), matching: find.byKey(key));

/// The drawing scrolls past: whatever is on screen must not keep a ticker.
Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

const _body = PersonalizeStepBody(step: PersonalizeStep.searchBar);

void _startFlowTests() {
  group('start flow, search bar step', () {
    testWidgets('the bottom bar draws the tab capsule and a round search '
        'button, no field at the top', (tester) async {
      await _pump(tester, _body, style: 'bottomBar');

      expect(find.byKey(_tabs), findsOneWidget);
      expect(find.byKey(_searchButton), findsOneWidget);
      expect(find.byKey(_fieldTop), findsNothing);
      await _leave(tester);
    });

    testWidgets('the bottom bar search button opens into a field, '
        'animated', (tester) async {
      await _pump(tester, _body, style: 'bottomBar');
      expect(find.byKey(_fieldBottom), findsNothing, reason: 'starts closed');

      await _wait(tester, const Duration(milliseconds: 1500));

      expect(find.byKey(_fieldBottom), findsOneWidget);
      expect(find.byKey(_tabs), findsOneWidget);
      await _leave(tester);
    });

    testWidgets('with animations off, the bottom bar stays closed and still', (
      tester,
    ) async {
      await _pump(tester, _body, style: 'bottomBar', disableAnimations: true);

      await _wait(tester, const Duration(seconds: 3));

      expect(find.byKey(_tabs), findsOneWidget);
      expect(find.byKey(_searchButton), findsOneWidget);
      expect(find.byKey(_fieldBottom), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      await _leave(tester);
    });

    testWidgets('collapsing draws a field at the top and the tab capsule '
        'without the search button', (tester) async {
      await _pump(tester, _body, style: 'collapsing');
      await _wait(tester, const Duration(milliseconds: 1500));

      expect(find.byKey(_fieldTop), findsOneWidget);
      expect(find.byKey(_tabs), findsOneWidget);
      expect(find.byKey(_searchButton), findsNothing);
      expect(find.byKey(_fieldBottom), findsNothing);
      await _leave(tester);
    });

    testWidgets('choosing collapsing redraws the search: the button goes, '
        'the top field comes', (tester) async {
      await _pump(tester, _body, style: 'bottomBar');

      await tester.tap(find.byKey(_collapsingCard));
      await _settle(tester);

      expect(find.byKey(_fieldTop), findsOneWidget);
      expect(find.byKey(_tabs), findsOneWidget);
      expect(find.byKey(_searchButton), findsNothing);
      await _leave(tester);
    });
  });
}

void _cardsTests() {
  group('settings, search bar cards', () {
    const cards = PersonalizeStepCards(step: PersonalizeStep.searchBar);

    testWidgets('the bottom bar card draws the tab capsule and the round '
        'search button', (tester) async {
      await _pump(tester, cards);

      expect(_in(_bottomBarCard, _tabs), findsOneWidget);
      expect(_in(_bottomBarCard, _searchButton), findsOneWidget);
      expect(_in(_bottomBarCard, _fieldTop), findsNothing);
      await _leave(tester);
    });

    testWidgets('the collapsing card draws the top field and the tab capsule '
        'without the search button', (tester) async {
      await _pump(tester, cards);

      expect(_in(_collapsingCard, _fieldTop), findsOneWidget);
      expect(_in(_collapsingCard, _tabs), findsOneWidget);
      expect(_in(_collapsingCard, _searchButton), findsNothing);
      await _leave(tester);
    });

    testWidgets('with animations off, the cards hold no running animation', (
      tester,
    ) async {
      await _pump(tester, cards, disableAnimations: true);

      await _wait(tester, const Duration(seconds: 3));

      expect(_in(_bottomBarCard, _searchButton), findsOneWidget);
      expect(find.byKey(_fieldBottom), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      await _leave(tester);
    });
  });
}

void _destinationsTests() {
  final l10n = lookupL10n(const Locale('en'));
  final activity = find.descendant(
    of: find.byKey(_tabs),
    matching: find.text(AdaptiveDestinationEnum.activity.label(l10n)),
  );
  final saved = AppConfig.threadsEnabled;
  tearDown(() => AppConfig.threadsEnabled = saved);

  Finder tab(AdaptiveDestinationEnum d) => find.descendant(
    of: find.byKey(_tabs),
    matching: find.text(d.label(l10n)),
  );

  group('drawn tabs show the destinations of the real phone bar', () {
    testWidgets('threads on: the Activity tab is drawn', (tester) async {
      AppConfig.threadsEnabled = true;
      await _pump(tester, _body, style: 'bottomBar');

      expect(activity, findsOneWidget);
      await _leave(tester);
    });

    testWidgets('threads off: no Activity tab, as in the real bar', (
      tester,
    ) async {
      AppConfig.threadsEnabled = false;
      await _pump(tester, _body, style: 'bottomBar');

      expect(activity, findsNothing);
      expect(tab(AdaptiveDestinationEnum.contacts), findsOneWidget);
      expect(tab(AdaptiveDestinationEnum.rooms), findsOneWidget);
      await _leave(tester);
    });

    testWidgets('no Settings tab: Settings opens from the account avatar', (
      tester,
    ) async {
      for (final threads in [true, false]) {
        AppConfig.threadsEnabled = threads;
        await _pump(tester, _body, style: 'bottomBar');

        expect(tab(AdaptiveDestinationEnum.settings), findsNothing);
        await _leave(tester);
      }
    });
  });
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  _startFlowTests();
  _cardsTests();
  _destinationsTests();
}
