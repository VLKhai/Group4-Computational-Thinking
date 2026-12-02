import 'package:flutter_test/flutter_test.dart';
import 'package:finance_assistant/widgets/budget_dialog.dart';

void main() {
  test('parseVnd reads amounts with or without separators', () {
    expect(parseVnd('1,000,000'), 1000000);
    expect(parseVnd('1.000.000'), 1000000);
    expect(parseVnd(' 500000 '), 500000);
    expect(parseVnd('35k'), isNull);
    expect(parseVnd(''), isNull);
  });
}
