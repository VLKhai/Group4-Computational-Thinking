import 'package:finance_assistant/api.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _report(List<Map<String, dynamic>> routes) => {
  'month': '2026-11',
  'summary': {
    'total_income': 0,
    'total_expenses': 45000,
    'remaining': -45000,
    'savings_goal': 0,
    'goal_achieved': false,
  },
  'budget': [],
  'transactions': [],
  'advice': [],
  'questions': [],
  'routes': routes,
  'daily_expenses': [],
  'outside_month': [],
};

void main() {
  test('report keeps one route per item, including unread items', () {
    final report = Report(
      _report([
        {'requested': 'manual', 'used': 'bank', 'fallback': true},
        {'requested': 'bank', 'used': null, 'fallback': false},
      ]),
    );

    expect(report.routes[0].requested, 'manual');
    expect(report.routes[0].used, 'bank');
    expect(report.routes[0].fallback, isTrue);
    expect(report.routes[1].used, isNull);
  });

  test('clarification answers serialize the backend identifiers and reply', () {
    const answer = ClarificationAnswer(
      kind: 'missing_field',
      transactionId: 'T03',
      answer: '12/10',
    );

    expect(answer.toJson(), {
      'kind': 'missing_field',
      'transaction_id': 'T03',
      'answer': '12/10',
    });
    expect(
      Question({
        'kind': 'missing_field',
        'message': 'When did this happen?',
        'transaction_id': 'T03',
      }).canAnswer,
      isTrue,
    );
    expect(
      Question({
        'kind': 'duplicate',
        'message': 'Merged into another transaction.',
        'transaction_id': 'T03',
      }).canAnswer,
      isFalse,
    );
  });
}
