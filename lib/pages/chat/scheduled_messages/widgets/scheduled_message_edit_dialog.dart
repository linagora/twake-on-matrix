import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ScheduledMessageEditDialog extends StatefulWidget {
  const ScheduledMessageEditDialog({
    super.key,
    required this.initialText,
    required this.onSave,
  });

  final String initialText;
  final Future<String?> Function(String text) onSave;

  @override
  State<ScheduledMessageEditDialog> createState() =>
      _ScheduledMessageEditDialogState();
}

class _ScheduledMessageEditDialogState
    extends State<ScheduledMessageEditDialog> {
  late final _text = TextEditingController(text: widget.initialText);
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    String? error;
    try {
      error = await widget.onSave(_text.text.trim());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted) return;
    if (error == null) return Navigator.of(context).pop();
    setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final colors = LinagoraSysColors.material();
    return PopScope(
      canPop: !_isSaving,
      child: ValueListenableBuilder(
        valueListenable: _text,
        builder: (context, value, _) {
          final canSave = !_isSaving && value.text.trim().isNotEmpty;
          return ConfirmationDialogBuilder(
            title: l10n.edit,
            confirmText: l10n.save,
            cancelText: l10n.cancel,
            isScrollContentEnabled: true,
            confirmBackgroundButtonColor: canSave
                ? colors.primary
                : colors.surfaceVariant,
            confirmLabelButtonColor: canSave
                ? Colors.white
                : colors.onSurfaceVariant,
            cancelLabelButtonColor: _isSaving ? colors.onSurfaceVariant : null,
            additionalWidgetContent: _field(colors),
            onConfirmButtonAction: canSave ? _save : null,
            onCancelButtonAction: _isSaving
                ? null
                : () => Navigator.of(context).pop(),
          );
        },
      ),
    );
  }

  Widget _field(LinagoraSysColors colors) => TextField(
    controller: _text,
    autofocus: true,
    readOnly: _isSaving,
    minLines: 1,
    maxLines: 8,
    decoration: InputDecoration(
      errorText: _error,
      errorMaxLines: 3,
      border: OutlineInputBorder(
        borderSide: BorderSide(color: colors.outline),
        borderRadius: BorderRadius.circular(4),
      ),
    ),
  );
}
