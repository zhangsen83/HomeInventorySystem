import 'package:simpan/features/insights/domain/insights.dart';
import 'package:simpan/features/insights/data/insights_repository.dart';

class FakeInsightsRepository implements InsightsRepository {
  FakeInsightsRepository({this.spend = const [], this.wasteRows = const [], this.budgetRm});
  final List<SpendRow> spend;
  final List<WasteRow> wasteRows;
  double? budgetRm;

  bool _in(DateTime d, DateTime from, DateTime to) => !d.isBefore(from) && d.isBefore(to);

  @override
  Future<List<SpendRow>> spending(DateTime from, DateTime to) async =>
      spend.where((r) => _in(r.day, from, to)).toList();

  @override
  Future<List<WasteRow>> waste(DateTime from, DateTime to) async =>
      wasteRows.where((r) => _in(r.day, from, to)).toList();

  @override
  Future<double?> budget() async => budgetRm;

  @override
  Future<void> setBudget(double? rm) async => budgetRm = rm;
}

/// A month like the Figma's October (RM 486.20 spent, RM 23.40 wasted) plus the month before it.
FakeInsightsRepository sampleInsights({DateTime? month}) {
  final m0 = month ?? DateTime.now();
  SpendRow s(int m, int d, String c, double a) =>
      (day: DateTime(m0.year, m0.month + (m - 10), d), category: c, amount: a);
  WasteRow w(int d, String n, String c, double a) =>
      (day: DateTime(m0.year, m0.month, d), name: n, category: c, amount: a, reason: 'expired',
          qty: 1, unit: 'pcs');
  return FakeInsightsRepository(
    budgetRm: 600,
    spend: [
      s(9, 12, 'dairy', 458.70),
      s(10, 3, 'vegetables', 80), s(10, 5, 'dairy', 52), s(10, 9, 'poultry', 96),
      s(10, 16, 'fruits', 56), s(10, 18, 'meat', 26), s(10, 18, 'dairy', 55), s(10, 22, 'other', 121.2),
    ],
    wasteRows: [
      w(4, 'Baby spinach', 'vegetables', 4.2), w(11, 'Baby spinach', 'vegetables', 5.6),
      w(12, 'Gardenia bread', 'bakery', 4.2), w(20, 'Fresh milk', 'dairy', 4.1), w(25, 'Bananas', 'fruits', 5.3),
    ],
  );
}
