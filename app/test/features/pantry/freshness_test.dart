import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/pantry/domain/freshness.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';
import 'package:simpan/core/theme/theme.dart';

void main() {
  test('meter levels match design', () {
    expect([meterLevel(-3), meterLevel(0), meterLevel(1), meterLevel(2), meterLevel(5), meterLevel(9), meterLevel(18)],
        [0, 1, 1, 2, 3, 4, 5]);
  });
  test('meter colors', () {
    expect([0, 1, 2, 3, 4, 5].map(meterColor).toList(), [
      AppColors.meterEmpty, AppColors.urgent, AppColors.urgent,
      AppColors.soon, AppColors.fresh, AppColors.fresh,
    ]);
  });
  test('labels', () {
    expect(labelFor(-1), 'Expired'); expect(labelFor(-3), 'Expired 3 days ago');
    expect(labelFor(0), 'Today'); expect(labelFor(1), 'Tomorrow'); expect(labelFor(2), '2 days');
    expect(labelFor(13), '13 days'); expect(labelFor(14), '2 weeks');
    expect(labelFor(18), '3 weeks'); expect(labelFor(60), '2 months');
    expect(labelFor(180), '6 months'); expect(labelFor(364), '12 months');
    expect(labelFor(365), '1 year+'); expect(labelFor(400), '1 year+');
  });
  test('groups', () {
    expect([groupFor(-1), groupFor(0), groupFor(3), groupFor(4), groupFor(7), groupFor(8)], [
      PantryGroup.expired, PantryGroup.useFirst, PantryGroup.useFirst,
      PantryGroup.thisWeek, PantryGroup.thisWeek, PantryGroup.later,
    ]);
  });
  test('formatQty trims zeros', () {
    expect(formatQty(0.5, 'kg'), '0.5 kg'); expect(formatQty(1.0, 'bottle'), '1 bottle');
    expect(formatQty(1.25, 'kg'), '1.25 kg'); expect(formatQty(10, 'pcs'), '10 pcs');
  });
  test('formatRm', () {
    expect(formatRm(7.5), 'RM 7.50');
  });
  test('round2', () {
    expect(round2(1.005 + 0.0049), 1.01);
    expect(round2(0.004), 0);
    expect(round2(2.5), 2.5);
  });
  test('parseAmount', () {
    expect(parseAmount(' 1,5 '), 1.5);
    expect(parseAmount('2.25'), 2.25);
    expect(parseAmount('0.004'), 0.004);
    expect(parseAmount('abc'), isNull);
    expect(parseAmount('NaN'), isNull);
    expect(parseAmount('Infinity'), isNull);
    expect(parseAmount('1e308'), 1e308);
    expect(parseAmount('1e309'), isNull);
  });
  test('daysColor', () {
    expect(daysColor(-1), AppColors.urgent);
    expect(daysColor(4), AppColors.soon);
    expect(daysColor(20), AppColors.fresh);
  });
}
