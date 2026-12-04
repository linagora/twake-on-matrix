import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/auto_translations_controller.dart';
import 'package:twake_chat/pages/translation/message_translation_controller.dart';
import 'package:twake_chat/pages/translation/states/message_translation_state.dart';
import 'package:twake_chat/pages/translation/widgets/translated_message_text.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';

class MessageTranslationFrame extends ConsumerWidget {
  const MessageTranslationFrame({
    super.key,
    required this.roomId,
    required this.message,
    required this.original,
    required this.timestamp,
  });

  final String roomId;

  final TranslatableMessage message;

  final Widget original;

  final Widget timestamp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = messageTranslationControllerProvider(roomId);
    final entry = ref.watch(
      provider.select((translations) => translations[message.eventId]),
    );
    if (entry == null || !entry.appliesTo(message.text)) {
      return _automaticOrOriginal(ref);
    }
    return switch (entry) {
      MessageTranslating() => _translating(context),
      MessageTranslated(:final translation) => TranslatedMessageText(
        text: translation.text,
        onShowOriginal: () {
          ref.read(provider.notifier).showOriginal(message.eventId);
          _keepOriginal(ref);
        },
        timestamp: timestamp,
      ),
    };
  }

  void _keepOriginal(WidgetRef ref) => ref
      .read(autoTranslationsControllerProvider.notifier)
      .keepOriginal(message.eventId);

  Widget _automaticOrOriginal(WidgetRef ref) {
    final hasScribe = ref.watch(
      driveConfigProvider.select((config) => config.isEnabled),
    );
    if (!hasScribe) return original;
    final translation = ref.watch(
      autoTranslationsControllerProvider.select(
        (state) => state.shownFor(message.eventId, message.text),
      ),
    );
    if (translation == null) return original;
    return TranslatedMessageText(
      text: translation.text,
      onShowOriginal: () => _keepOriginal(ref),
      timestamp: timestamp,
    );
  }

  Widget _translating(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        original,
        Text(
          L10n.of(context)!.translatingMessage,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
