import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_controller.dart';
import 'package:twake_chat/pages/my_status/widgets/status_preset_view.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class MyStatusForm extends ConsumerStatefulWidget {
  const MyStatusForm({super.key, required this.userId, required this.saved});

  final String userId;
  final OwnStatus saved;

  @override
  ConsumerState<MyStatusForm> createState() => _MyStatusFormState();
}

class _MyStatusFormState extends ConsumerState<MyStatusForm> {
  static const _counterFrom = OwnStatus.maxMessageLength - 20;

  late final _text = TextEditingController(text: widget.saved.message);
  StatusPreset? _picked;
  var _isTextEdited = false;
  var _isSaving = false;

  StatusPreset get _preset => _picked ?? widget.saved.preset;

  @override
  void didUpdateWidget(MyStatusForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    final message = widget.saved.message ?? '';
    if (!_isTextEdited && _text.text != message) _text.text = message;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save(String? message) async {
    if (_isSaving) return;
    final l10n = L10n.of(context)!;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context)!;
    final controller = ref.read(
      ownStatusControllerProvider(widget.userId).notifier,
    );
    setState(() => _isSaving = true);
    try {
      await controller.save(
        OwnStatus(preset: _preset, message: message),
        onAccepted: () => _close(navigator, route),
      );
    } on DoNotDisturbRuleException {
      if (mounted) setState(() => _picked = null);
      _showFailure(navigator, l10n.statusDoNotDisturbFailed);
    } on OwnStatusException {
      _showFailure(navigator, l10n.statusSaveFailed);
    } on Exception catch (_, s) {
      Logs().w('Failed to save the own status', null, s);
      _showFailure(navigator, l10n.statusSaveFailed);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _close(NavigatorState navigator, Route<Object?> route) {
    if (!mounted) return;
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  void _showFailure(NavigatorState navigator, String text) {
    if (navigator.mounted) TwakeSnackBar.showError(navigator.context, text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.statusAvailability,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        RadioGroup<StatusPreset>(
          groupValue: _preset,
          onChanged: (preset) => setState(() => _picked = preset),
          child: Column(
            children: [
              for (final preset in StatusPreset.values)
                RadioListTile<StatusPreset>(
                  value: preset,
                  contentPadding: EdgeInsets.zero,
                  title: Text(preset.label(l10n)),
                  secondary: SizedBox(
                    width: 24,
                    child: Center(child: preset.indicator()),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          maxLength: OwnStatus.maxMessageLength,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: l10n.statusWhatAreYouUpTo,
            hintText: l10n.statusPlaceholder,
          ),
          buildCounter:
              (_, {required currentLength, required isFocused, maxLength}) =>
                  currentLength < _counterFrom
                  ? null
                  : Text('$currentLength/$maxLength'),
          onChanged: (_) => _isTextEdited = true,
          onSubmitted: (value) => unawaited(_save(value)),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: _isSaving || widget.saved.message == null
                  ? null
                  : () => unawaited(_save(null)),
              child: Text(l10n.clear),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _isSaving ? null : () => unawaited(_save(_text.text)),
              child: Text(l10n.save),
            ),
          ],
        ),
      ],
    );
  }
}
