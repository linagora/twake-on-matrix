import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import 'scheduled_messages_view_harness.dart';

void main() {
  setUp(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDown(() => getIt.reset());

  for (final (size, scale) in [
    (const Size(844, 390), 2.0),
    (const Size(390, 844), 3.0),
  ]) {
    testWidgets('the menu fits a $size screen with text x$scale and still '
        'reaches Cancel', (tester) async {
      final source = FakeScheduledMessageSource()
        ..messages = [scheduledMessage('a')];
      await pumpView(tester, source);
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      await tester.longPress(find.text('text a'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final cancel = find.widgetWithText(PullDownMenuItem, 'Cancel');
      await tester.ensureVisible(cancel);
      await tester.pumpAndSettle();
      await tester.tap(cancel);
      await tester.pumpAndSettle();

      expect(source.calls, contains('cancel a'));
    });
  }

  testWidgets('only Cancel is in the error colour', (tester) async {
    await pumpView(
      tester,
      FakeScheduledMessageSource()..messages = [scheduledMessage('a')],
    );

    await tester.longPress(find.text('text a'));
    await tester.pumpAndSettle();

    final error = LinagoraSysColors.material().error;
    final items = {
      for (final item in tester.widgetList<PullDownMenuItem>(
        find.byType(PullDownMenuItem),
      ))
        item.title: (
          icon: item.iconColor,
          text: item.itemTheme?.textStyle?.color,
        ),
    };
    expect(items['Cancel'], (icon: error, text: error));
    for (final title in ['Edit', 'Change time', 'Send now']) {
      expect(items[title]?.icon, isNull);
      expect(items[title]?.text, isNot(error));
    }
  });
}
