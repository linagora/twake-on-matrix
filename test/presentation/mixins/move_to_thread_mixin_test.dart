import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/policy/move_to_thread_policy.dart';
import 'package:twake_chat/domain/thread/repositories/thread_move_repository.dart';
import 'package:twake_chat/domain/thread/usecases/move_message_to_thread_usecase.dart';
import 'package:twake_chat/domain/thread/usecases/move_message_to_thread_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/mixins/move_to_thread_mixin.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'move_to_thread_mixin_test.mocks.dart';

class _MoveHost extends ConsumerStatefulWidget {
  const _MoveHost({super.key});

  @override
  ConsumerState<_MoveHost> createState() => _MoveHostState();
}

class _MoveHostState extends ConsumerState<_MoveHost> with MoveToThreadMixin {
  final List<String> openedThreads = [];

  @override
  void openMovedThread(String roomId, String threadRootId) =>
      openedThreads.add(threadRootId);

  @override
  Widget build(BuildContext context) => const SizedBox();
}

@GenerateNiceMocks([MockSpec<ThreadMoveRepository>()])
void main() {
  const roomId = '!room:example.com';
  const rootId = r'$quoted';

  late MockThreadMoveRepository repository;

  setUp(() {
    GetIt.instance.registerSingleton(ResponsiveUtils());
    repository = MockThreadMoveRepository();
    when(repository.findThreadRootFor(any)).thenAnswer((_) async => rootId);
  });

  tearDown(GetIt.instance.reset);

  Completer<void> givenSendWaits() {
    final sending = Completer<void>();
    when(
      repository.sendCopyToThread(
        any,
        threadRootId: anyNamed('threadRootId'),
        content: anyNamed('content'),
      ),
    ).thenAnswer((_) => sending.future);
    return sending;
  }

  const reply = MovableMessage(
    roomId: roomId,
    eventId: r'$reply',
    quotedEventId: rootId,
    traits: MoveToThreadPolicy.requiredTraits,
  );

  Future<void> moveReply(_MoveHostState host) =>
      host.moveToThreadAction(reply, content: () => const {'body': 'hello'});

  Future<_MoveHostState> pumpHost(WidgetTester tester, {Key? key}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          moveMessageToThreadUseCaseProvider.overrideWithValue(
            MoveMessageToThreadUseCase(
              repository,
              const MoveToThreadPolicy(threadsEnabled: true),
            ),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: _MoveHost(key: key)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.state<_MoveHostState>(find.byType(_MoveHost));
  }

  Future<void> confirmIfAsked(WidgetTester tester) async {
    await tester.pumpAndSettle();
    final confirm = find.text('Move');
    if (confirm.evaluate().isNotEmpty) {
      await tester.tap(confirm.first);
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'moveToThreadAction_calledAgainWhileTheMoveRuns_sendsAndRedactsOnce',
    (tester) async {
      final host = await pumpHost(tester);
      final sending = givenSendWaits();

      final first = moveReply(host);
      await confirmIfAsked(tester);
      final second = moveReply(host);
      await confirmIfAsked(tester);
      sending.complete();
      await tester.pumpAndSettle();
      await Future.wait([first, second]);

      verify(
        repository.sendCopyToThread(
          reply,
          threadRootId: rootId,
          content: anyNamed('content'),
        ),
      ).called(1);
      verify(repository.redact(reply)).called(1);
      expect(host.openedThreads, [rootId]);
    },
  );

  testWidgets('moveToThreadAction_afterAMoveEnds_canRunAgain', (tester) async {
    final host = await pumpHost(tester);
    givenSendWaits().complete();

    final first = moveReply(host);
    await confirmIfAsked(tester);
    await first;
    final second = moveReply(host);
    await confirmIfAsked(tester);
    await second;

    verify(repository.redact(reply)).called(2);
  });

  testWidgets(
    'moveToThreadAction_fromAReopenedChatWhileTheMoveRuns_sendsOnce',
    (tester) async {
      final closed = await pumpHost(tester);
      final sending = givenSendWaits();

      final first = moveReply(closed);
      await confirmIfAsked(tester);
      final reopened = await pumpHost(tester, key: const ValueKey('reopened'));
      final second = moveReply(reopened);
      await confirmIfAsked(tester);
      sending.complete();
      await tester.pumpAndSettle();
      await Future.wait([first, second]);

      expect(reopened, isNot(same(closed)));
      verify(
        repository.sendCopyToThread(
          reply,
          threadRootId: rootId,
          content: anyNamed('content'),
        ),
      ).called(1);
    },
  );

  testWidgets('moveToThreadAction_sendsTheContentReadAfterTheConfirmation', (
    tester,
  ) async {
    final host = await pumpHost(tester);
    givenSendWaits().complete();
    var body = 'before the edit';

    final move = host.moveToThreadAction(reply, content: () => {'body': body});
    await tester.pumpAndSettle();
    body = 'after the edit';
    await confirmIfAsked(tester);
    await move;

    verify(
      repository.sendCopyToThread(
        reply,
        threadRootId: rootId,
        content: {'body': 'after the edit'},
      ),
    ).called(1);
  });

  testWidgets(
    'moveToThreadAction_whenTheSendFails_showsAnErrorAndKeepsTheOriginal',
    (tester) async {
      final host = await pumpHost(tester);
      when(
        repository.sendCopyToThread(
          any,
          threadRootId: anyNamed('threadRootId'),
          content: anyNamed('content'),
        ),
      ).thenThrow(Exception('network'));

      final move = moveReply(host);
      await confirmIfAsked(tester);
      await move;
      await tester.pumpAndSettle();

      expect(find.text('The message could not be moved.'), findsOneWidget);
      verifyNever(repository.redact(any));
      expect(host.openedThreads, isEmpty);
    },
  );

  testWidgets(
    'moveToThreadAction_whenTheRedactionFails_saysSoAndOpensTheThread',
    (tester) async {
      final host = await pumpHost(tester);
      givenSendWaits().complete();
      when(repository.redact(any)).thenThrow(Exception('forbidden'));

      final move = moveReply(host);
      await confirmIfAsked(tester);
      await move;
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Moved to the thread, but the original could not be deleted.',
        ),
        findsOneWidget,
      );
      expect(host.openedThreads, [rootId]);
    },
  );

  testWidgets(
    'moveToThreadAction_whenThePageClosesDuringTheMove_opensNothing',
    (tester) async {
      final host = await pumpHost(tester);
      final sending = givenSendWaits();

      final move = moveReply(host);
      await confirmIfAsked(tester);
      await tester.pumpWidget(const SizedBox());
      sending.complete();
      await move;

      verify(repository.redact(reply)).called(1);
      expect(host.openedThreads, isEmpty);
    },
  );

  testWidgets('moveToThreadAction_whenCancelled_sendsNothing', (tester) async {
    final host = await pumpHost(tester);

    final move = moveReply(host);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel').first);
    await tester.pumpAndSettle();
    await move;

    verifyNever(
      repository.sendCopyToThread(
        any,
        threadRootId: anyNamed('threadRootId'),
        content: anyNamed('content'),
      ),
    );
    expect(host.openedThreads, isEmpty);
  });
}
