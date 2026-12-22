import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/insights.dart';

abstract class InsightsRepository {
  /// Purchases with a purchase date in [from, to).
  Future<List<SpendRow>> spending(DateTime from, DateTime to);

  /// Waste logged in [from, to), Malaysia time.
  Future<List<WasteRow>> waste(DateTime from, DateTime to);

  Future<double?> budget();
  Future<void> setBudget(double? rm);
}

String _d(DateTime d) => d.toIso8601String().substring(0, 10);
double _n(Object? v) => (v as num).toDouble();

class SupabaseInsightsRepository implements InsightsRepository {
  SupabaseInsightsRepository([SupabaseClient? client]) : _db = client ?? Supabase.instance.client;
  final SupabaseClient _db;

  @override
  Future<List<SpendRow>> spending(DateTime from, DateTime to) async {
    // Same money as the spending_by_month view (purchased_qty x unit_price), but per line.
    final rows = await _db
        .from('inventory_items')
        .select('purchase_date, category, purchased_qty, unit_price')
        .gte('purchase_date', _d(from))
        .lt('purchase_date', _d(to));
    return [
      for (final r in rows)
        (
          day: DateTime.parse(r['purchase_date'] as String),
          category: r['category'] as String,
          amount: _n(r['purchased_qty']) * _n(r['unit_price']),
        ),
    ];
  }

  @override
  Future<List<WasteRow>> waste(DateTime from, DateTime to) async {
    // Bounds in Malaysia time (UTC+8), as waste_by_month counts them.
    String ts(DateTime d) => '${_d(d)}T00:00:00+08:00';
    final rows = await _db
        .from('waste_logs')
        .select('logged_at, item_name, category, loss_amount, reason, quantity_wasted, unit, inventory_items(unit)')
        .gte('logged_at', ts(from))
        .lt('logged_at', ts(to));
    return [
      for (final r in rows)
        (
          day: DateTime.parse(r['logged_at'] as String).toUtc().add(const Duration(hours: 8)),
          name: r['item_name'] as String,
          category: r['category'] as String,
          amount: _n(r['loss_amount']),
          reason: r['reason'] as String, // 'expired' or 'discarded'
          qty: _n(r['quantity_wasted']),
          // Older rows have no unit of their own: take it from the item while it still exists.
          unit: r['unit'] as String? ?? (r['inventory_items'] as Map?)?['unit'] as String?,
        ),
    ];
  }

  @override
  Future<double?> budget() async {
    final row = await _db.from('profiles').select('monthly_budget').maybeSingle();
    final v = row?['monthly_budget'];
    return v == null ? null : _n(v);
  }

  @override
  Future<void> setBudget(double? rm) async {
    final id = _db.auth.currentUser!.id;
    await _db.from('profiles').upsert({'id': id, 'monthly_budget': rm});
  }
}
