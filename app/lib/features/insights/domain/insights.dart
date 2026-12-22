import '../../pantry/domain/categories.dart';
import '../../pantry/domain/freshness.dart';

/// A purchase line: what was bought, when, for how much (FR8).
typedef SpendRow = ({DateTime day, String category, double amount});

/// A waste log: what went in the bin, when, how much of it and for how much (FR9).
/// [unit] is null on old rows whose item is gone; they show without an amount.
typedef WasteRow = ({
  DateTime day,
  String name,
  String category,
  double amount,
  String reason, // 'expired' or 'discarded'
  double qty,
  String? unit,
});

/// "3 pcs · thrown away" (or just "thrown away" when the unit is unknown), as on the waste bill.
String wasteLine(double? qty, String? unit, String what) =>
    qty == null || unit == null ? what : '${formatQty(qty, unit)} · $what';

String wasteReason(String reason) => reason == 'expired' ? 'expired' : 'thrown away';

/// The same food, added up across every time it was wasted in the period.
class WastedItem {
  WastedItem(this.rows);
  final List<WasteRow> rows; // oldest first
  String get name => rows.first.name;
  String get category => rows.first.category;
  int get times => rows.length;
  double get lost => round2(rows.fold(0.0, (s, r) => s + r.amount));
  /// One unit across every time, or null when they differ (then the total amount is left out).
  String? get unit => rows.map((r) => r.unit).toSet().length == 1 ? rows.first.unit : null;
  double get qty => round2(rows.fold(0.0, (s, r) => s + r.qty));
  /// "expired" or "thrown away" when every time was the same, else "wasted".
  String get what => rows.map((r) => wasteReason(r.reason)).toSet().length == 1
      ? wasteReason(rows.first.reason)
      : 'wasted';
  String get line => wasteLine(qty, unit, what);
}

enum Span { month, year }

/// One period of Insights, built from raw rows so every total and bar adds up to the same money.
class Insights {
  Insights._({
    required this.spent,
    required this.wasted,
    required this.prevSpent,
    required this.bars,
    required this.groups,
    required this.mostWasted,
  });

  final double spent, wasted, prevSpent;
  final List<({String label, double spent, double wasted})> bars;
  final List<({String group, double spent})> groups; // largest first, "Everything else" last
  final List<WastedItem> mostWasted;

  bool get empty => spent == 0 && wasted == 0;

  /// Change against the previous period, or null when there is nothing to compare with.
  double? get change => prevSpent == 0 ? null : (spent - prevSpent) / prevSpent;

  double get wasteShare => spent == 0 ? 0 : wasted / spent;

  static DateTime start(Span s, DateTime anchor) =>
      s == Span.month ? DateTime(anchor.year, anchor.month) : DateTime(anchor.year);

  static DateTime end(Span s, DateTime anchor) => s == Span.month
      ? DateTime(anchor.year, anchor.month + 1)
      : DateTime(anchor.year + 1); // exclusive

  static DateTime previous(Span s, DateTime anchor) =>
      s == Span.month ? DateTime(anchor.year, anchor.month - 1) : DateTime(anchor.year - 1);

  factory Insights.build({
    required Span span,
    required DateTime anchor,
    required List<SpendRow> spend,
    required List<WasteRow> waste,
    required double prevSpent,
  }) {
    // Month: weeks 1-5 by day of month (1-7, 8-14, ...). Year: the 12 months.
    final n = span == Span.month ? ((end(span, anchor).subtract(const Duration(days: 1)).day + 6) ~/ 7) : 12;
    int bucket(DateTime d) => span == Span.month ? (d.day - 1) ~/ 7 : d.month - 1;
    const months = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
    final s = List<double>.filled(n, 0), w = List<double>.filled(n, 0);
    for (final r in spend) {
      s[bucket(r.day)] += r.amount;
    }
    for (final r in waste) {
      w[bucket(r.day)] += r.amount;
    }

    final byGroup = <String, double>{};
    for (final r in spend) {
      byGroup.update(groupOf(r.category), (v) => v + r.amount, ifAbsent: () => r.amount);
    }
    final groups = byGroup.entries.where((e) => e.key != 'Everything else').toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // Three named groups, the rest folded together, so the list never needs a legend.
    final other = groups.skip(3).fold<double>(0, (t, e) => t + e.value) + (byGroup['Everything else'] ?? 0);

    final byItem = <String, List<WasteRow>>{};
    for (final r in [...waste]..sort((a, b) => a.day.compareTo(b.day))) {
      (byItem[r.name.toLowerCase()] ??= []).add(r);
    }

    return Insights._(
      spent: round2(s.fold(0, (a, b) => a + b)),
      wasted: round2(w.fold(0, (a, b) => a + b)),
      prevSpent: round2(prevSpent),
      bars: [
        for (var i = 0; i < n; i++)
          (
            label: span == Span.month ? 'Week ${i + 1}' : months[i],
            spent: round2(s[i]),
            wasted: round2(w[i]),
          ),
      ],
      groups: [
        for (final e in groups.take(3)) (group: e.key, spent: round2(e.value)),
        if (other > 0) (group: 'Everything else', spent: round2(other)),
      ],
      mostWasted: ([for (final rows in byItem.values) WastedItem(rows)]
            ..sort((a, b) => b.lost.compareTo(a.lost)))
          .take(4)
          .toList(),
    );
  }
}

/// FR10 budget pace: what the month will cost at the rate so far.
double projectedMonthSpend(double spent, DateTime today) {
  final days = DateTime(today.year, today.month + 1, 0).day;
  return spent / today.day * days;
}
