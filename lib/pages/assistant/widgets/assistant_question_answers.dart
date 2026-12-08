import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/assistant/datasources_impl/assistant_source.provider.dart';
import 'package:twake_chat/domain/assistant/entities/assistant_answer.dart';
import 'package:twake_chat/domain/assistant/entities/assistant_question.dart';
import 'package:twake_chat/domain/assistant/policy/open_question_policy.dart';
import 'package:twake_chat/domain/assistant/policy/open_question_policy.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/assistant/providers/assistant_answer_controller.dart';
import 'package:twake_chat/pages/assistant/providers/assistant_question_providers.dart';
import 'package:twake_chat/pages/assistant/states/assistant_answer_state.dart';

class AssistantQuestionAnswers extends ConsumerWidget {
  const AssistantQuestionAnswers({
    super.key,
    required this.userId,
    required this.roomId,
    required this.askerId,
    required this.eventId,
    required this.readMessages,
    required this.padding,
  });

  final String userId;
  final String roomId;
  final String askerId;
  final String eventId;
  final Iterable<QuestionMessage> Function() readMessages;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final question = _openQuestion(
      ref.watch(openQuestionPolicyProvider),
      ref.watch(assistantClockProvider),
    );
    if (question == null) return const SizedBox.shrink();
    ref.watch(assistantQuestionExpiredProvider(question.closesAt));
    final position = Scrollable.maybeOf(context)?.position;
    ref.listen(
      myAssistantUserIdProvider(userId),
      (_, _) => _keepAtBottom(context, position),
    );
    if (ref.watch(myAssistantUserIdProvider(userId)).value != askerId) {
      return const SizedBox.shrink();
    }
    final provider = assistantAnswerControllerProvider(
      userId: userId,
      roomId: roomId,
      questionEventId: eventId,
    );
    final state = ref.watch(provider);
    final l10n = L10n.of(context)!;
    final language = Localizations.localeOf(context).languageCode;
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OverflowBar(
            spacing: LinagoraSpacing.base,
            overflowSpacing: LinagoraSpacing.base,
            children: [
              for (final answer in AssistantAnswer.values)
                LinagoraButton(
                  label: switch (answer) {
                    AssistantAnswer.yes => l10n.yes,
                    AssistantAnswer.no => l10n.no,
                  },
                  variant: LinagoraButtonVariant.outlined,
                  onPressed: state is AssistantAnswerReady
                      ? () => _ifStillOpen(
                          ref,
                          question,
                          () => ref
                              .read(provider.notifier)
                              .answer(answer.wordFor(language)),
                        )
                      : null,
                ),
            ],
          ),
          if (state is AssistantAnswerFailed)
            LinagoraButton(
              label: l10n.tapToRetry,
              icon: Icons.refresh,
              variant: LinagoraButtonVariant.text,
              onPressed: () => _ifStillOpen(
                ref,
                question,
                () => ref.read(provider.notifier).retry(),
              ),
            ),
        ],
      ),
    );
  }

  OpenQuestion? _openQuestion(
    OpenQuestionPolicy policy,
    DateTime Function() clock,
  ) {
    final question = policy.find(
      newestFirst: readMessages(),
      ownUserId: userId,
      askerIds: {askerId},
      now: clock(),
    );
    return question?.eventId == eventId ? question : null;
  }

  void _keepAtBottom(BuildContext context, ScrollPosition? position) {
    if (position == null || position.maxScrollExtent - position.pixels > 2) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) position.jumpTo(position.maxScrollExtent);
    });
  }

  void _ifStillOpen(
    WidgetRef ref,
    OpenQuestion question,
    Future<void> Function() send,
  ) {
    final stillOpen = _openQuestion(
      ref.read(openQuestionPolicyProvider),
      ref.read(assistantClockProvider),
    );
    if (stillOpen == null) {
      ref.invalidate(assistantQuestionExpiredProvider(question.closesAt));
      return;
    }
    unawaited(send());
  }
}
