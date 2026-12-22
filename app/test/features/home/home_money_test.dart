import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/home/domain/home_money.dart';
import 'package:simpan/features/insights/domain/insights.dart';

WasteRow w(DateTime d, String name, String cat, double a) =>
    (day: d, name: name, category: cat, amount: a, reason: 'expired', qty: 1, unit: 'pcs');

void main() {
  test('four Monday weeks end with this week', () {
    final today = DateTime(2026, 10, 20); // a Tuesday
    expect(fourWeeksStart(today), DateTime(2026, 9, 28));
    final bars = lastFourWeeks(today, [
      (day: DateTime(2026, 9, 28), category: 'dairy', amount: 10),
      (day: DateTime(2026, 10, 4), category: 'dairy', amount: 5), // Sunday: still week 1
      (day: DateTime(2026, 10, 19, 15), category: 'dairy', amount: 7), // this Monday, afternoon
      (day: DateTime(2026, 9, 27), category: 'dairy', amount: 99), // before the chart
    ], [w(DateTime(2026, 10, 6), 'Milk', 'dairy', 2.5)]);
    expect(bars.map((b) => b.label), ['28 Sep', '5 Oct', '12 Oct', 'This week']);
    expect(bars.map((b) => b.spent), [15, 0, 0, 7]);
    expect(bars.map((b) => b.wasted), [0, 2.5, 0, 0]);
    expect(bars.last.current, isTrue);
  });

  test('a category with most of the waste gets a tip', () {
    final d = DateTime(2026, 10, 5);
    expect(
      wasteTip([w(d, 'Milk', 'dairy', 6), w(d, 'Yogurt', 'dairy', 4), w(d, 'Bread', 'bakery', 2)]),
      "Dairy was 83% of this month's waste. Try smaller packs.",
    );
  });

  test('otherwise an item thrown away twice, otherwise nothing', () {
    final d = DateTime(2026, 10, 5);
    final spread = [
      w(d, 'Spinach', 'vegetables', 3), w(d, 'spinach', 'vegetables', 1),
      w(d, 'Bread', 'bakery', 3), w(d, 'Milk', 'dairy', 3), w(d, 'Apple', 'fruits', 3),
    ];
    expect(wasteTip(spread), 'Spinach went in the bin 2 times this month.');
    expect(wasteTip([w(d, 'Bread', 'bakery', 3), w(d, 'Milk', 'dairy', 3), w(d, 'Apple', 'fruits', 3)]), isNull);
    expect(wasteTip([w(d, 'Milk', 'dairy', 3)]), isNull); // one log is too little to generalise from
  });
}
