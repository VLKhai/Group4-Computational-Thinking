import 'package:finance_assistant/api.dart';
import 'package:finance_assistant/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('preview items read what the server understood', () {
    final item = PreviewItem({
      'channel': 'auto',
      'used': 'manual',
      'readable': true,
      'amount': 35000,
      'type': 'Expense',
      'date': null,
      'needs_date': true,
      'description': 'tiem banh mai',
      'category': 'Other',
      'needs_category': true,
      'ambiguous': false,
    });

    expect(item.needsDate, isTrue);
    expect(item.date, isNull);
    expect(item.needsCategory, isTrue);
    expect(item.amount, 35000);
  });

  test('an unreadable preview has no amount', () {
    final item = PreviewItem({'channel': 'auto', 'used': null, 'readable': false});
    expect(item.readable, isFalse);
    expect(item.amount, isNull);
    expect(item.needsDate, isFalse);
  });

  test('meal reminders are due for an hour from their time', () {
    final lunch = mealReminders.firstWhere((m) => m.id == 'lunch');
    expect(lunch.time, '11:00');
    expect(lunch.dueAt(DateTime(2026, 12, 1, 10, 59)), isFalse);
    expect(lunch.dueAt(DateTime(2026, 12, 1, 11, 0)), isTrue);
    expect(lunch.dueAt(DateTime(2026, 12, 1, 11, 59)), isTrue);
    expect(lunch.dueAt(DateTime(2026, 12, 1, 12, 0)), isFalse);
  });

  test('both reminders come before the meal they are for', () {
    expect(mealReminders.map((m) => m.id), ['lunch', 'dinner']);
    expect(mealReminders.every((m) => m.hour < 12 || (m.hour >= 17 && m.hour < 19)), isTrue);
  });
}
