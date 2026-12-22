import '../../insights/domain/insights.dart';
import '../../pantry/domain/categories.dart';

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// One bar of Home's "Last 4 weeks" chart.
typedef WeekBar = ({String label, double spent, double wasted, bool current});

/// Monday of the week three weeks before [today]'s: where the 4-week chart starts.
DateTime fourWeeksStart(DateTime today) {
  final day = DateTime(today.year, today.month, today.day);
  return day.subtract(Duration(days: day.weekday - 1 + 21));
}

/// Spending and waste in the four Monday-to-Sunday weeks ending with [today]'s week.
List<WeekBar> lastFourWeeks(DateTime today, List<SpendRow> spend, List<WasteRow> waste) {
  final start = fourWeeksStart(today);
  final s = List<double>.filled(4, 0), w = List<double>.filled(4, 0);
  int? week(DateTime d) {
    final days = DateTime(d.year, d.month, d.day).difference(start).inDays;
    return days >= 0 && days < 28 ? days ~/ 7 : null; // ~/ truncates, so -1 day would land in week 0
  }
  for (final r in spend) {
    final i = week(r.day);
    if (i != null) s[i] += r.amount;
  }
  for (final r in waste) {
    final i = week(r.day);
    if (i != null) w[i] += r.amount;
  }
  return [
    for (var i = 0; i < 4; i++)
      (
        label: i == 3 ? 'This week' : '${start.add(Duration(days: 7 * i)).day} ${_mon[start.add(Duration(days: 7 * i)).month - 1]}',
        spent: s[i],
        wasted: w[i],
        current: i == 3,
      ),
  ];
}

const _tips = {
  'dairy': 'Try smaller packs.',
  'vegetables': 'Buy greens closer to the day you cook.',
  'fruits': 'Buy a few at a time.',
  'bakery': 'Freeze half the loaf.',
  'meat': "Freeze what you won't cook in two days.",
  'poultry': "Freeze what you won't cook in two days.",
  'seafood': "Freeze what you won't cook in two days.",
};

/// One line about this month's waste, or null when there is too little to say anything true.
String? wasteTip(List<WasteRow> monthWaste) {
  final total = monthWaste.fold<double>(0, (t, r) => t + r.amount);
  if (monthWaste.length < 2 || total <= 0) return null;
  final byCat = <String, double>{};
  final times = <String, int>{};
  for (final r in monthWaste) {
    byCat.update(r.category, (v) => v + r.amount, ifAbsent: () => r.amount);
    times.update(r.name.toLowerCase(), (v) => v + 1, ifAbsent: () => 1);
  }
  final top = byCat.entries.reduce((a, b) => b.value > a.value ? b : a);
  final share = top.value / total;
  if (share >= 0.4) {
    final tip = _tips[top.key];
    return "${categoryLabel(top.key)} was ${(share * 100).round()}% of this month's waste."
        "${tip == null ? '' : ' $tip'}";
  }
  final again = times.entries.reduce((a, b) => b.value > a.value ? b : a);
  if (again.value >= 2) {
    final name = monthWaste.firstWhere((r) => r.name.toLowerCase() == again.key).name;
    return '$name went in the bin ${again.value} times this month.';
  }
  return null;
}
