import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../format.dart';
import '../state.dart';

const questionStyles = <String, (String, IconData)>{
  'ambiguous': ('Needs your decision', Icons.help_outline_rounded),
  'unknown_category': ('Unknown category', Icons.sell_outlined),
  'unreadable': ("Couldn't be read", Icons.broken_image_outlined),
  'missing_field': ('Missing date', Icons.event_busy_rounded),
  'duplicate': ('Duplicate merged', Icons.copy_rounded),
  'transfer': ('Internal transfer', Icons.swap_horiz_rounded),
  'routed': ('Read another way', Icons.alt_route_rounded),
};

const categoryChoices = defaultCategoryChoices;

String categoryLabel(String key) => key.replaceAll('/', ' · ');

/// Asks [question] in a dialog and sends the reply. Returns false if the user cancelled.
Future<bool> answerQuestion(
  BuildContext context,
  AppState state,
  Question question,
) async {
  final answer = await showDialog<String>(
    context: context,
    builder: (_) => AnswerDialog(question: question),
  );
  if (answer == null) return false;
  try {
    await state.answerQuestion(question, answer);
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
  return true;
}

class AnswerDialog extends StatefulWidget {
  const AnswerDialog({super.key, required this.question});

  final Question question;

  @override
  State<AnswerDialog> createState() => _AnswerDialogState();
}

class _AnswerDialogState extends State<AnswerDialog> {
  String? _selected;
  String? _date;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final available = AppScope.of(context).categoryChoices;
    _selected = switch (widget.question.kind) {
      'ambiguous' => 'income',
      'unknown_category' => available.isNotEmpty ? available.first : 'Other',
      _ => null,
    };
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      helpText: 'When did this happen?',
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1),
      // Start on the month being analysed (it differs from today for the sample month).
      initialDate: DateTime.parse(_date ?? AppScope.of(context).today),
    );
    if (picked != null) setState(() => _date = isoDate(picked));
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.question.kind;
    final availableCategories = AppScope.of(context).categoryChoices;
    final choices = switch (kind) {
      'ambiguous' => const {
        'income': 'Income',
        'repayment': 'Repayment / shared money',
      },
      'unknown_category' => {
        for (final category in availableCategories)
          category: categoryLabel(category),
      },
      _ => const <String, String>{},
    };
    final selected = choices.containsKey(_selected)
        ? _selected
        : (choices.isNotEmpty ? choices.keys.first : null);
    final answer = choices.isNotEmpty ? selected : _date;

    return AlertDialog(
      title: Text(questionStyles[kind]?.$1 ?? 'Answer question'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.question.message),
          const SizedBox(height: 16),
          if (choices.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: selected,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: kind == 'ambiguous' ? 'Choose an answer' : 'Category',
              ),
              items: [
                for (final entry in choices.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _selected = value),
            )
          else
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_rounded),
              label: Text(_date == null ? 'Choose the date' : longDate(_date!)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: answer == null || answer.isEmpty
              ? null
              : () => Navigator.pop(context, answer),
          child: const Text('Apply answer'),
        ),
      ],
    );
  }
}
