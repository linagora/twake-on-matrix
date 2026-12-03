import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/auto_translate_setting_controller.dart';
import 'package:twake_chat/pages/translation/providers/auto_translate_setting_provider.dart';
import 'package:twake_chat/pages/translation/translation_failure_message.dart';
import 'package:twake_chat/pages/translation/translation_language_label.dart';
import 'package:twake_chat/pages/translation/widgets/translation_language_sheet.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class AutoTranslateSettingTile extends ConsumerWidget {
  const AutoTranslateSettingTile({super.key});

  static const _label = TranslationLanguageLabel();
  static const _failureMessage = TranslationFailureMessage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wanted = ref.watch(autoTranslateSettingControllerProvider);
    final l10n = L10n.of(context)!;
    final stored = ref.watch(autoTranslateSettingProvider).value;
    final setting = wanted?.setting ?? stored;
    final language = setting?.language;
    final controller = ref.read(
      autoTranslateSettingControllerProvider.notifier,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile.adaptive(
          key: const ValueKey('auto_translate_switch'),
          value: language != null,
          title: Text(l10n.autoTranslateTitle),
          subtitle: Text(l10n.autoTranslateHelp),
          onChanged: stored == null || wanted?.saving == true
              ? null
              : (on) => _save(
                  context,
                  on
                      ? controller.turnOn(
                          languageCode: Localizations.localeOf(
                            context,
                          ).languageCode,
                        )
                      : controller.turnOff(),
                ),
        ),
        if (language != null)
          ListTile(
            key: const ValueKey('auto_translate_language'),
            title: Text(l10n.autoTranslateLanguage),
            subtitle: Text(_label.of(l10n, language)),
            onTap: () => _choose(context, controller),
          ),
      ],
    );
  }

  Future<void> _choose(
    BuildContext context,
    AutoTranslateSettingController controller,
  ) async {
    final language = await TranslationLanguageSheet.show(context);
    if (language == null || !context.mounted) return;
    await _save(context, controller.choose(language));
  }

  Future<void> _save(BuildContext context, Future<void> saving) async {
    try {
      await saving;
    } on AutoTranslateSaveFailed catch (error) {
      if (!context.mounted) return;
      final message = _failureMessage.of(L10n.of(context)!, error);
      if (message != null) TwakeSnackBar.show(context, message);
    }
  }
}
