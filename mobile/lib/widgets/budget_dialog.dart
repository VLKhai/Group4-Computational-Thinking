import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../state.dart';

const budgetCategories = [
  'Food',
  'Transport',
  'Education',
  'Entertainment',
  'Shopping',
  'Other',
];

/// Reads "1,000,000", "1.000.000" or "1000000" as VND; null when it is not a whole number.
int? parseVnd(String text) => int.tryParse(text.replaceAll(RegExp(r'[\s,.]'), ''));

/// Lets the user set a monthly limit for each category and the savings goal.
/// Starts from the user's saved values, else the limits in use by the server.
Future<void> editBudgetAndGoal(BuildContext context) async {
  final state = AppScope.of(context);
  final messenger = ScaffoldMessenger.of(context);

  var limits = Map<String, int>.of(state.userBudget);
  var goal = state.userSavingsGoal;
  if (limits.length < budgetCategories.length || goal == null) {
    try {
      final config = await state.api.config();
      final configured = {
        for (final e in (config['budget'] as Map).entries) e.key as String: e.value as int,
      };
      limits = {...configured, ...limits};
      goal ??= config['savings_goal'] as int;
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
  }
  if (!context.mounted) return;

  final controllers = {
    for (final c in budgetCategories)
      c: TextEditingController(text: '${limits[c] ?? ''}'),
  };
  final goalController = TextEditingController(text: '$goal');
  String? problem;

  final result = await showDialog<(Map<String, int>, int)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: const Text('Budget and savings goal'),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text('Monthly limit for each category'),
              for (final c in budgetCategories)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: TextField(
                    controller: controllers[c],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: c, suffixText: 'VND'),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: goalController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Savings goal this month',
                  suffixText: 'VND',
                ),
              ),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    problem!,
                    style: TextStyle(color: Theme.of(dialogContext).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = {
                for (final c in budgetCategories) c: parseVnd(controllers[c]!.text),
              };
              final newGoal = parseVnd(goalController.text);
              if (parsed.values.any((v) => v == null || v <= 0)) {
                setDialogState(() => problem = 'Every limit must be a whole number above 0.');
                return;
              }
              if (newGoal == null || newGoal < 0) {
                setDialogState(() => problem = 'The goal must be a whole number, 0 or more.');
                return;
              }
              Navigator.pop(dialogContext, (parsed.cast<String, int>(), newGoal));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  for (final controller in controllers.values) {
    controller.dispose();
  }
  goalController.dispose();
  if (result != null) await state.setBudgetAndGoal(result.$1, result.$2);
}
