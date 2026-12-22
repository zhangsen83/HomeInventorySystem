import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/history.dart';
import '../domain/pantry_item.dart';
import 'pantry_repository.dart';

String _date(DateTime d) => d.toIso8601String().substring(0, 10);

class SupabasePantryRepository implements PantryRepository {
  SupabasePantryRepository([SupabaseClient? client])
      : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;

  @override
  Future<List<PantryItem>> activeItems() async {
    final rows = await _db
        .from('inventory_with_risk')
        .select()
        .order('days_left', ascending: true)
        .order('name', ascending: true);
    return rows.map(PantryItem.fromRow).toList();
  }

  Future<void> _resolve(String id, String action, double qty) => _db
      .rpc('resolve_item', params: {'p_item_id': id, 'p_action': action, 'p_qty': qty});

  @override
  Future<void> markUsed(String id, double qty) => _resolve(id, 'consumed', qty);

  @override
  Future<void> discard(String id, double qty) => _resolve(id, 'discarded', qty);

  @override
  Future<List<HistoryEntry>> history() async {
    // shortcut: the newest 300 only, enough for months of use; page it if someone needs more.
    final rows = await _db
        .from('pantry_events')
        .select('*, inventory_items(expiry_date)')
        .order('happened_at', ascending: false)
        .limit(300);
    return rows.map(HistoryEntry.fromRow).toList();
  }

  // The server re-checks the 7-day and expiry rules, so the app can't get around them.
  @override
  Future<void> putBack(String entryId) => _db.rpc('put_back', params: {'p_event_id': entryId});

  @override
  Future<void> remove(String id) =>
      _db.from('inventory_items').delete().eq('id', id);

  @override
  Future<void> update(String id,
      {String? name,
      String? category,
      String? unit,
      Storage? storage,
      double? quantity,
      double? unitPrice,
      DateTime? expiryDate}) async {
    final patch = <String, dynamic>{
      'name': ?name,
      'category': ?category,
      'unit': ?unit,
      'storage': ?storage?.name,
      'unit_price': ?unitPrice,
      if (expiryDate != null) ...{
        'expiry_date': _date(expiryDate),
        'expiry_source': 'manual',
      },
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (quantity != null) {
      patch['quantity'] = quantity;
      final row = await _db
          .from('inventory_items')
          .select('quantity, purchased_qty')
          .eq('id', id)
          .single();
      final cur = (row['quantity'] as num).toDouble();
      if (quantity > cur) {
        patch['purchased_qty'] =
            (row['purchased_qty'] as num).toDouble() + quantity - cur;
      }
    }
    await _db.from('inventory_items').update(patch).eq('id', id);
  }

  @override
  Future<void> add(
      {required String name,
      required String category,
      required Storage storage,
      required double quantity,
      required String unit,
      required double unitPrice,
      DateTime? expiryDate}) async {
    var expiry = expiryDate;
    if (expiry == null) {
      final days = (await shelfLifeDays())[category] ?? 14;
      final n = DateTime.now();
      expiry = DateTime(n.year, n.month, n.day + days);
    }
    await _db.from('inventory_items').insert({
      'name': name,
      'category': category,
      'storage': storage.name,
      'quantity': quantity,
      'purchased_qty': quantity,
      'unit': unit,
      'unit_price': unitPrice,
      'expiry_date': _date(expiry),
      'expiry_source': expiryDate == null ? 'estimated' : 'printed',
    });
  }

  @override
  Future<Map<String, int>> shelfLifeDays() async {
    final rows =
        await _db.from('category_shelf_life').select('category, default_days');
    return {
      for (final r in rows) r['category'] as String: (r['default_days'] as num).toInt()
    };
  }
}
