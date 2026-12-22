import 'package:flutter/painting.dart';

import '../../../core/theme/theme.dart';
import 'pantry_item.dart';

int meterLevel(int d) => d < 0
    ? 0
    : d <= 1
    ? 1
    : d == 2
    ? 2
    : d <= 5
    ? 3
    : d <= 14
    ? 4
    : 5;

Color meterColor(int level) => level == 0
    ? AppColors.meterEmpty
    : level <= 2
    ? AppColors.urgent
    : level == 3
    ? AppColors.soon
    : AppColors.fresh;

String labelFor(int d) {
  if (d <= -2) return 'Expired ${-d} days ago';
  if (d == -1) return 'Expired';
  if (d == 0) return 'Today';
  if (d == 1) return 'Tomorrow';
  if (d < 14) return '$d days';
  if (d < 60) return '${(d / 7).round()} weeks';
  if (d < 365) return '${(d / 30).round()} months';
  return '1 year+';
}

PantryGroup groupFor(int d) => d < 0
    ? PantryGroup.expired
    : d <= 3
    ? PantryGroup.useFirst
    : d <= 7
    ? PantryGroup.thisWeek
    : PantryGroup.later;

Color daysColor(int daysLeft) =>
    daysLeft < 0 ? AppColors.urgent : meterColor(meterLevel(daysLeft));

/// Rounds to numeric(10,2), as the server stores it.
double round2(double v) => (v * 100).round() / 100;

/// Accepts comma decimals; null unless the result is a finite number.
double? parseAmount(String s) {
  final v = double.tryParse(s.trim().replaceAll(',', '.'));
  return v != null && v.isFinite ? v : null;
}

/// 2 dp with trailing zeros dropped: 1.50 -> "1.5", 2.00 -> "2".
String trimNum(double v) =>
    v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String formatQty(double q, String unit) => '${trimNum(q)} $unit';

String formatRm(double v) => 'RM ${v.toStringAsFixed(2)}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "24 Oct 2026", as written on Malaysian receipts and in the Figma.
String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Units you measure rather than count: only these take fractions (0.5 kg, 250 ml).
const _measured = {'g', 'kg', 'ml', 'L'};

/// Whether a quantity in [unit] may have decimals. A line that already holds a fraction
/// keeps it, so a weighed item scanned from a receipt (0.28 of a pack) can still be edited.
bool qtyAcceptsDecimals(String unit, [double current = 0]) =>
    _measured.contains(unit) || current != current.roundToDouble();

/// What the + / - buttons add, and the smallest quantity, for [unit].
({double step, double min}) qtyStep(String unit) => switch (unit) {
  'kg' || 'L' => (step: 0.5, min: 0.1),
  'g' || 'ml' => (step: 50, min: 1),
  _ => (step: 1, min: 1),
};
