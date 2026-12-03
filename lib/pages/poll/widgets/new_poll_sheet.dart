import 'package:flutter/material.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/policy/new_poll_rules.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class NewPollSheet extends StatefulWidget {
  const NewPollSheet({super.key});

  static const createKey = ValueKey('new_poll_create');
  static const questionKey = ValueKey('new_poll_question');
  static const addOptionKey = ValueKey('new_poll_add_option');
  static const multipleKey = ValueKey('new_poll_multiple');

  static ValueKey<String> optionKey(int index) =>
      ValueKey('new_poll_option_$index');

  @override
  State<NewPollSheet> createState() => _NewPollSheetState();
}

class _NewPollSheetState extends State<NewPollSheet> {
  static const _rules = NewPollRules();

  final _question = TextEditingController();
  final _options = [TextEditingController(), TextEditingController()];
  var _allowsMultipleAnswers = false;

  NewPoll? get _poll => _rules.read(
    question: _question.text,
    options: [for (final option in _options) option.text],
    allowsMultipleAnswers: _allowsMultipleAnswers,
  );

  @override
  void dispose() {
    _question.dispose();
    for (final option in _options) {
      option.dispose();
    }
    super.dispose();
  }

  void _addOption() => setState(() => _options.add(TextEditingController()));

  void _removeOption(int index) =>
      setState(() => _options.removeAt(index).dispose());

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(context, l10n),
            _textField(
              key: NewPollSheet.questionKey,
              controller: _question,
              label: l10n.pollQuestion,
              hint: l10n.pollQuestionHint,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.pollOptions,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (var i = 0; i < _options.length; i++) _optionField(l10n, i),
            if (_options.length < NewPollRules.maxOptions)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: NewPollSheet.addOptionKey,
                  onPressed: _addOption,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.addPollOption),
                ),
              ),
            SwitchListTile(
              key: NewPollSheet.multipleKey,
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.allowMultipleAnswers),
              value: _allowsMultipleAnswers,
              onChanged: (value) =>
                  setState(() => _allowsMultipleAnswers = value),
            ),
            const SizedBox(height: 8),
            _createButton(l10n),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, L10n l10n) => Row(
    children: [
      Expanded(
        child: Text(
          l10n.newPoll,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      IconButton(
        tooltip: l10n.close,
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );

  Widget _optionField(L10n l10n, int index) => Row(
    children: [
      Expanded(
        child: _textField(
          key: NewPollSheet.optionKey(index),
          controller: _options[index],
          hint: l10n.pollOptionHint(index + 1),
        ),
      ),
      if (_options.length > NewPollRules.minOptions)
        IconButton(
          tooltip: l10n.removePollOption(index + 1),
          icon: const Icon(Icons.close),
          onPressed: () => _removeOption(index),
        ),
    ],
  );

  Widget _textField({
    required Key key,
    required TextEditingController controller,
    required String hint,
    String? label,
  }) => TextField(
    key: key,
    controller: controller,
    maxLength: NewPollRules.maxTextLength,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(labelText: label, hintText: hint),
    onChanged: (_) => setState(() {}),
  );

  Widget _createButton(L10n l10n) {
    final poll = _poll;
    return FilledButton(
      key: NewPollSheet.createKey,
      onPressed: poll == null ? null : () => Navigator.of(context).pop(poll),
      child: Text(l10n.create),
    );
  }
}
