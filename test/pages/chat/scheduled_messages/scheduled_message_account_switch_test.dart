import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import 'scheduled_messages_view_harness.dart';

void main() {
  late FakeScheduledMessageSource source;
  late bool isActive;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    isActive = true;
    source = FakeScheduledMessageSource()..messages = [scheduledMessage('a')];
  });
  tearDown(() => getIt.reset());

  testWidgets('hides the list once another account is active', (tester) async {
    final other = FakeScheduledMessageSource()
      ..messages = [scheduledMessage('b')];
    await pumpView(
      tester,
      source,
      setup: ScheduledViewSetup(
        isActiveAccount: () => isActive,
        otherAccountSource: other,
      ),
    );
    expect(find.text('text a'), findsOneWidget);

    isActive = false;
    ProviderScope.containerOf(
      tester.element(find.byType(ScheduledMessagesView)),
    ).invalidate(scheduledMessageSourceProvider);
    await tester.pumpAndSettle();

    expect(find.text('text a'), findsNothing);
    expect(find.text('text b'), findsNothing);
  });
}
