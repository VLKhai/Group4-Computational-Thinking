import 'dart:convert';

import 'package:finance_assistant/api.dart';
import 'package:finance_assistant/state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _sampleSettingsJson({int goal = 500000}) => {
  'savings_goal': goal,
  'budget': {
    'Food': 1000000,
    'Transport': 300000,
    'Education': 400000,
    'Entertainment': 300000,
    'Shopping': 300000,
    'Other': 200000,
  },
  'priority': {
    'Food/Meals': 'Essential',
    'Food/Coffee': 'Low',
    'Food/Delivery': 'Low',
    'Transport': 'Essential',
    'Education': 'Essential',
    'Entertainment': 'Low',
    'Shopping': 'Low',
    'Other': 'Essential',
  },
};

void main() {
  test('AccountSettings round-trips JSON and resolves priorityKeysFor', () {
    final settings = AccountSettings.fromJson(_sampleSettingsJson());
    expect(settings.savingsGoal, 500000);
    expect(settings.priorityKeysFor('Food'), ['Food/Meals', 'Food/Coffee', 'Food/Delivery']);
    expect(settings.priorityKeysFor('Transport'), ['Transport']);
    expect(settings.toJson(), {
      'savings_goal': 500000,
      'budget': _sampleSettingsJson()['budget'],
      'priority': _sampleSettingsJson()['priority'],
    });
  });

  test('AppState isolates savings goal and category settings per account email', () async {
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

    final bobRaw = jsonDecode(prefs.getString('settings_bob@example.com')!) as Map<String, dynamic>;
    expect(bobRaw['savings_goal'], 800000);
  });

  test('updateCategorySettings updates budget and priorities and validates bounds', () async {
    SharedPreferences.setMockInitialValues({
      'accountEmail': 'alice@example.com',
      'settings_alice@example.com': jsonEncode(_sampleSettingsJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    final state = AppState.fromPrefs(prefs);

    await state.updateCategorySettings(
      category: 'Transport',
      limit: 450000,
      priority: 'Low',
    );
    expect(state.accountSettings!.budget['Transport'], 450000);
    expect(state.accountSettings!.priority['Transport'], 'Low');

    await state.updateCategorySettings(
      category: 'Food',
      limit: 1200000,
      subPriorities: {'Food/Coffee': 'Essential', 'Delivery': 'Low'},
    );
    expect(state.accountSettings!.budget['Food'], 1200000);
    expect(state.accountSettings!.priority['Food/Coffee'], 'Essential');
    expect(state.accountSettings!.priority['Food/Delivery'], 'Low');

    expect(() => state.updateSavingsGoal(-1), throwsArgumentError);
    expect(
      () => state.updateCategorySettings(category: 'Transport', limit: 0),
      throwsArgumentError,
    );
  });
}
