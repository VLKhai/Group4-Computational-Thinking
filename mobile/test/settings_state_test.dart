import 'dart:convert';

import 'package:finance_assistant/api.dart';
import 'package:finance_assistant/state.dart';
import 'package:finance_assistant/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _sampleSettingsJson({int goal = 500000}) => {
  'savings_goal': goal,
  'budget': {
    'Food': 1000000,
    'Transport': 300000,
    'Entertainment': 300000,
    'Other': 200000,
  },
  'priority': {
    'Food/Meals': 'Essential',
    'Food/Coffee': 'Low',
    'Transport': 'Essential',
    'Entertainment': 'Low',
    'Other': 'Essential',
  },
  'keywords': {
    'Food/Meals': ['com', 'pho'],
    'Food/Coffee': ['cafe', 'highlands'],
    'Transport': ['xang'],
    'Entertainment': ['cgv'],
    'Other': ['dien'],
  },
};

void main() {
  test('AccountSettings derives subcategories and categoryChoices dynamically', () {
    final settings = AccountSettings.fromJson(_sampleSettingsJson());
    expect(settings.subcategories, {'Food': ['Meals', 'Coffee']});
    expect(settings.categoryChoices, [
      'Food/Meals',
      'Food/Coffee',
      'Food',
      'Transport',
      'Entertainment',
      'Other',
    ]);
    expect(settings.toJson()['savings_goal'], 500000);
  });

  test('AppState isolates savings goal and categories per account email', () async {
    SharedPreferences.setMockInitialValues({
      'accountName': 'Alice',
      'accountEmail': 'alice@example.com',
      'settings_alice@example.com': jsonEncode(_sampleSettingsJson(goal: 1500000)),
      'settings_bob@example.com': jsonEncode(_sampleSettingsJson(goal: 800000)),
    });
    final prefs = await SharedPreferences.getInstance();
    final aliceState = AppState.fromPrefs(prefs);
    expect(aliceState.accountSettings?.savingsGoal, 1500000);

    await aliceState.updateSavingsGoal(2200000);
    expect(aliceState.accountSettings?.savingsGoal, 2200000);

    // Bob's stored settings remain untouched.
    final bobRaw = jsonDecode(prefs.getString('settings_bob@example.com')!) as Map<String, dynamic>;
    expect(bobRaw['savings_goal'], 800000);
  });

  test('add, rename, and delete categories update settings and migrate references', () async {
    SharedPreferences.setMockInitialValues({
      'accountEmail': 'alice@example.com',
      'settings_alice@example.com': jsonEncode(_sampleSettingsJson()),
      'clarificationAnswers': [
        jsonEncode({
          'kind': 'unknown_category',
          'transaction_id': 'T01',
          'answer': 'Entertainment',
        }),
        jsonEncode({
          'kind': 'unknown_category',
          'transaction_id': 'T02',
          'answer': 'Food/Coffee',
        }),
      ],
      'monthTotals': jsonEncode({
        '2026-09': {'Entertainment': 200000, 'Food': 900000, 'Food/Coffee': 150000},
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final state = AppState.fromPrefs(prefs);

    await state.addCategory(
      name: 'Pets',
      limit: 400000,
      priority: 'Low',
      keywords: ['PetShop', 'vet', 'petshop'],
    );
    expect(state.accountSettings!.budget['Pets'], 400000);
    expect(state.accountSettings!.keywords['Pets'], ['petshop', 'vet']);

    await state.updateCategory(
      oldName: 'Entertainment',
      newName: 'Fun',
      limit: 350000,
      priority: 'Low',
      keywords: ['cgv', 'steam'],
    );
    expect(state.accountSettings!.budget.containsKey('Entertainment'), isFalse);
    expect(state.accountSettings!.budget['Fun'], 350000);
    expect(state.clarificationAnswers[0].answer, 'Fun');
    expect(state.monthTotals['2026-09']!['Fun'], 200000);
    expect(state.monthTotals['2026-09']!.containsKey('Entertainment'), isFalse);

    // Other cannot be deleted or renamed.
    expect(() => state.deleteCategory('Other'), throwsArgumentError);
    expect(
      () => state.updateCategory(
        oldName: 'Other',
        newName: 'Misc',
        limit: 200000,
        priority: 'Essential',
        keywords: const [],
      ),
      throwsArgumentError,
    );

    await state.deleteCategory('Fun');
    expect(state.accountSettings!.budget.containsKey('Fun'), isFalse);
    expect(state.clarificationAnswers[0].answer, 'Other');
  });

  test('categoryStyle gives custom categories a label icon instead of transfer arrows', () {
    expect(categoryStyle('Transfer').$2, Icons.swap_horiz_rounded);
    expect(categoryStyle('Pets').$2, Icons.label_rounded);
  });
}
