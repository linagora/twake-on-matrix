import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/assistant_consent/exceptions/assistant_consent_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/assistant_request/providers/assistant_request_answer_controller.dart';
import 'package:twake_chat/pages/chat/assistant_request/providers/waiting_assistant_request_provider.dart';

class AssistantRequestCard extends ConsumerWidget {
  const AssistantRequestCard({
    super.key,
    required this.userId,
    required this.roomId,
    required this.displayNameOf,
  });

  final String userId;
  final String roomId;
  final String Function(String userId) displayNameOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = ref
        .watch(waitingAssistantRequestProvider(userId: userId, roomId: roomId))
        .value;
    if (request == null) return const SizedBox.shrink();
    final answerProvider = assistantRequestAnswerControllerProvider(
      userId: userId,
      roomId: roomId,
      request: request,
    );
    final answer = ref.watch(answerProvider);
    final l10n = L10n.of(context)!;
    final theme = Theme.of(context);
    final name = displayNameOf(request.requesterId);
    void send(bool accepted) =>
        ref.read(answerProvider.notifier).answer(accepted: accepted);
    return Material(
      key: const ValueKey('assistant_request_card'),
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LinagoraSpacing.base * 2,
          LinagoraSpacing.base * 1.5,
          LinagoraSpacing.base * 2,
          LinagoraSpacing.base,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.assistantRequestTitle(name),
              style: LinagoraTextStyle.material().titleSmall,
            ),
            const SizedBox(height: LinagoraSpacing.base * 0.5),
            Text(
              l10n.assistantRequestHelp(name),
              style: LinagoraTextStyle.material().bodySmall,
            ),
            if (answer.error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: LinagoraSpacing.base),
                child: Text(
                  error is AssistantConsentAnswerForbidden
                      ? l10n.assistantRequestAnswerForbidden
                      : l10n.assistantRequestAnswerFailed,
                  style: LinagoraTextStyle.material().bodySmall.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: LinagoraSpacing.base,
              overflowSpacing: LinagoraSpacing.base,
              children: [
                LinagoraButton(
                  key: const ValueKey('assistant_request_refuse'),
                  label: l10n.assistantRequestRefuse,
                  variant: LinagoraButtonVariant.outlined,
                  onPressed: answer.isLoading ? null : () => send(false),
                ),
                LinagoraButton(
                  key: const ValueKey('assistant_request_accept'),
                  label: l10n.assistantRequestAccept,
                  variant: LinagoraButtonVariant.outlined,
                  onPressed: answer.isLoading ? null : () => send(true),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
