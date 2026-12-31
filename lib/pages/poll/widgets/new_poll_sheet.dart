import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/policy/new_poll_rules.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TwakeAppBar(
            title: l10n.newPoll,
            context: context,
            centerTitle: true,
            isDialog: true,
            leading: TwakeIconButton(
              icon: Icons.close_outlined,
              onTap: Navigator.of(context).pop,
              tooltip: l10n.close,
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: _form(l10n),
            ),
          ),
        ],
      ),
    );
  }

  Widget _form(L10n l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      _textField(
        key: NewPollSheet.questionKey,
        controller: _question,
        label: l10n.pollQuestion,
        hint: l10n.pollQuestionHint,
      ),
      const SizedBox(height: 8),
      Text(l10n.pollOptions, style: LinagoraTextStyle.material().titleSmall),
      for (var i = 0; i < _options.length; i++) _optionField(l10n, i),
      if (_options.length < NewPollRules.maxOptions)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: LinagoraButton(
            key: NewPollSheet.addOptionKey,
            variant: LinagoraButtonVariant.text,
            icon: Icons.add,
            label: l10n.addPollOption,
            onPressed: _addOption,
          ),
        ),
      SwitchListTile(
        key: NewPollSheet.multipleKey,
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.allowMultipleAnswers),
        value: _allowsMultipleAnswers,
        onChanged: (value) => setState(() => _allowsMultipleAnswers = value),
      ),
      const SizedBox(height: 8),
      _createButton(l10n),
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
        TwakeIconButton(
          icon: Icons.close,
          tooltip: l10n.removePollOption(index + 1),
          onTap: () => _removeOption(index),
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
    decoration: InputDecoration(labelText: label, hintText: hint, filled: true),
    onChanged: (_) => setState(() {}),
  );

  Widget _createButton(L10n l10n) {
    final poll = _poll;
    return LinagoraButton(
      key: NewPollSheet.createKey,
      label: l10n.create,
      onPressed: poll == null ? null : () => Navigator.of(context).pop(poll),
    );
  }
}
