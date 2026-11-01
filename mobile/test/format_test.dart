import 'package:finance_assistant/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('vnd groups thousands and marks negatives', () {
    expect(vnd(2765000), '2,765,000 ₫');
    expect(vnd(45000), '45,000 ₫');
    expect(vnd(-500), '−500 ₫');
  });

  test('compact shortens axis values', () {
    expect(compact(1500000), '1.5M');
    expect(compact(45000), '45k');
  });

  test('dates format from ISO', () {
    expect(shortDate('2026-10-05'), 'Oct 5');
    expect(monthLabel('2026-10'), 'October 2026');
    expect(isoDate(DateTime(2026, 10, 5)), '2026-10-05');
  });
}
