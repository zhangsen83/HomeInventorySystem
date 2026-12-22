import 'package:simpan/features/pantry/domain/freshness.dart' show round2;
import 'package:simpan/features/pantry/domain/history.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';
import 'package:simpan/features/pantry/data/pantry_repository.dart';

String _d(DateTime d) => d.toIso8601String().substring(0, 10);

class FakePantryRepository implements PantryRepository {
  FakePantryRepository([List<PantryItem> items = const []]) : _items = [...items];

  final List<PantryItem> _items;
  final List<String> calls = [];
  bool failNext = false;
  Map<String, int> shelfLife = {};
  /// Args of the last successful-or-failed add() call.
  Map<String, Object?>? lastAdd;
  /// What left the pantry, newest first; tests may seed it too.
  final List<HistoryEntry> events = [];
  final Map<String, PantryItem> _gone = {}; // fully used or thrown, kept so it can be put back
  DateTime Function() now = DateTime.now;

  void _mutate(String call) {
    calls.add(call);
    if (failNext) {
      failNext = false;
      throw Exception('fake failure');
    }
  }

  PantryItem _copy(PantryItem i,
          {String? name, String? category, String? unit, Storage? storage, double? quantity,
          double? unitPrice, double? purchasedQty, DateTime? expiryDate}) =>
      PantryItem(
        id: i.id, name: name ?? i.name, category: category ?? i.category, unit: unit ?? i.unit,
        storage: storage ?? i.storage, quantity: quantity ?? i.quantity,
        purchasedQty: purchasedQty ?? i.purchasedQty,
        unitPrice: unitPrice ?? i.unitPrice, daysLeft: i.daysLeft,
        estimated: expiryDate != null ? false : i.estimated,
        receiptId: i.receiptId, purchaseDate: i.purchaseDate,
        expiryDate: expiryDate ?? i.expiryDate,
      );

  void _resolve(String id, double qty, [HistoryAction action = HistoryAction.used]) {
    // Mirrors resolve_item on numeric(10,2): over-quantity rejects, equal closes.
    final i = _items.indexWhere((x) => x.id == id);
    final item = _items[i];
    final q = item.quantity;
    if (qty > q) throw Exception('Invalid quantity');
    events.insert(0, HistoryEntry(
      id: 'e${events.length + 1}', itemId: id, name: item.name, category: item.category,
      unit: item.unit, qty: qty, unitPrice: item.unitPrice, action: action, at: now(),
      expiry: item.expiryDate,
    ));
    if (qty == q) {
      _gone[id] = _items.removeAt(i);
    } else {
      _items[i] = _copy(_items[i], quantity: round2(q - qty));
    }
  }

  @override
  Future<List<PantryItem>> activeItems() async => [..._items]
    ..sort((a, b) {
      final c = a.daysLeft.compareTo(b.daysLeft);
      return c != 0 ? c : a.name.compareTo(b.name);
    });

  @override
  Future<void> markUsed(String id, double qty) async {
    _mutate('markUsed:$id:$qty');
    _resolve(id, qty);
  }

  @override
  Future<void> discard(String id, double qty) async {
    _mutate('discard:$id:$qty');
    _resolve(id, qty, HistoryAction.thrown);
  }

  @override
  Future<List<HistoryEntry>> history() async => [...events];

  @override
  Future<void> putBack(String entryId) async {
    _mutate('putBack:$entryId');
    final k = events.indexWhere((e) => e.id == entryId);
    final e = events[k];
    final why = e.blocked(now());
    if (why != null) throw Exception(why);
    final i = _items.indexWhere((x) => x.id == e.itemId);
    if (i >= 0) {
      _items[i] = _copy(_items[i], quantity: round2(_items[i].quantity + e.qty));
    } else {
      _items.add(_copy(_gone.remove(e.itemId)!, quantity: e.qty));
    }
    events[k] = HistoryEntry(
      id: e.id, itemId: e.itemId, name: e.name, category: e.category, unit: e.unit, qty: e.qty,
      unitPrice: e.unitPrice, action: e.action, at: e.at, expiry: e.expiry, restoredAt: now(),
    );
  }

  @override
  Future<void> remove(String id) async {
    _mutate('remove:$id');
    _items.removeWhere((x) => x.id == id);
  }

  @override
  Future<void> update(String id,
      {String? name, String? category, String? unit, Storage? storage, double? quantity,
      double? unitPrice, DateTime? expiryDate}) async {
    final fields = [
      if (name != null) 'name=$name',
      if (category != null) 'category=$category',
      if (unit != null) 'unit=$unit',
      if (storage != null) 'storage=${storage.name}',
      if (quantity != null) 'quantity=$quantity',
      if (unitPrice != null) 'unitPrice=$unitPrice',
      if (expiryDate != null) 'expiryDate=${_d(expiryDate)}',
    ];
    for (final f in fields) {
      calls.add('update:$id:$f');
    }
    if (failNext) {
      failNext = false;
      throw Exception('fake failure');
    }
    final i = _items.indexWhere((x) => x.id == id);
    final cur = _items[i];
    _items[i] = _copy(cur,
        name: name, category: category, unit: unit, storage: storage, quantity: quantity, unitPrice: unitPrice,
        purchasedQty: quantity != null && quantity > cur.quantity
            ? cur.purchasedQty + quantity - cur.quantity
            : null,
        expiryDate: expiryDate);
  }

  @override
  Future<void> add({required String name, required String category,
      required Storage storage, required double quantity, required String unit,
      required double unitPrice, DateTime? expiryDate}) async {
    lastAdd = {
      'name': name, 'category': category, 'storage': storage, 'quantity': quantity,
      'unit': unit, 'unitPrice': unitPrice, 'expiryDate': expiryDate,
    };
    _mutate('add:$name');
    final today = DateTime.now();
    final exp = expiryDate ??
        today.add(Duration(days: shelfLife[category] ?? 14));
    _items.add(PantryItem(
      id: 'new-${_items.length}', name: name, category: category, unit: unit,
      storage: storage, quantity: quantity, purchasedQty: quantity,
      unitPrice: unitPrice, daysLeft: exp.difference(today).inDays,
      estimated: expiryDate == null, receiptId: null,
      purchaseDate: today, expiryDate: exp,
    ));
  }

  @override
  Future<Map<String, int>> shelfLifeDays() async => shelfLife;
}
