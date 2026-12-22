import 'package:supabase_flutter/supabase_flutter.dart';

typedef MonthTotals = ({double spent, double wasted});

abstract class SummaryRepository {
  /// Money spent on groceries and lost to waste in the month containing [day] (FR8, FR9).
  Future<MonthTotals> monthTotals(DateTime day);

  /// The name to greet the user by, or null when none is set.
  Future<String?> displayName();
}

class SupabaseSummaryRepository implements SummaryRepository {
  SupabaseSummaryRepository([SupabaseClient? client]) : _db = client ?? Supabase.instance.client;
  final SupabaseClient _db;

  static String _month(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-01';

  static double _sum(List<Map<String, dynamic>> rows, String col) =>
      rows.fold(0, (s, r) => s + (r[col] as num).toDouble());

  @override
  Future<MonthTotals> monthTotals(DateTime day) async {
    final m = _month(day);
    final (spent, wasted) = await (
      _db.from('spending_by_month').select('spent').eq('month', m),
      _db.from('waste_by_month').select('wasted').eq('month', m),
    ).wait;
    return (spent: _sum(spent, 'spent'), wasted: _sum(wasted, 'wasted'));
  }

  @override
  Future<String?> displayName() async {
    final row = await _db.from('profiles').select('display_name').maybeSingle();
    final name = (row?['display_name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) return name;
    // No name yet: the part of the email before @, capitalised.
    final email = _db.auth.currentUser?.email;
    if (email == null || !email.contains('@')) return null;
    final local = email.split('@').first;
    return local.isEmpty ? null : '${local[0].toUpperCase()}${local.substring(1)}';
  }
}
