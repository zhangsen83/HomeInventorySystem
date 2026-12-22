import '../../pantry/domain/categories.dart';
import '../../pantry/domain/freshness.dart';

double _n(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

/// One line of a scanned receipt, editable on the Review screen before saving.
class ReceiptLine {
  ReceiptLine({
    String? id,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    this.discount = 0,
    required this.category,
    String? unit,
    this.isFood = true,
    this.needsReview = false,
    this.include = true,
    this.expiry,
    this.storage,
  }) : unit = unit ?? defaultUnit(category),
       id = id ?? 'l${_next++}';

  static int _next = 0;
  final String id; // local key, so spoken matches survive edits and re-ordering
  String name, category, unit;
  String? storage; // null = the category's default storage
  double quantity, unitPrice, discount;
  bool isFood, needsReview, include;
  DateTime? expiry; // null = estimated from the category on save

  /// What was charged for the line, after the discount.
  double get total => round2((quantity * unitPrice - discount).clamp(0, double.infinity));

  factory ReceiptLine.fromJson(Map<String, dynamic> j) {
    final food = j['is_food'] != false && j['is_product'] != false;
    final cat = j['category'] as String? ?? 'other';
    return ReceiptLine(
      name: j['name'] as String,
      quantity: _n(j['quantity']),
      unitPrice: _n(j['unit_price']),
      discount: _n(j['discount']),
      category: categoryLabels.containsKey(cat) ? cat : 'other',
      isFood: food,
      needsReview: j['needs_review'] == true,
      include: food,
    );
  }

  /// The shape confirm_receipt reads.
  Map<String, dynamic> toJson() => {
    'name': name,
    'quantity': quantity,
    'unit_price': unitPrice,
    'discount': discount,
    'category': category,
    'unit': unit,
    if (expiry != null) 'expiry_date': expiry!.toIso8601String().substring(0, 10),
    if (expiry != null) 'expiry_source': 'printed',
    'storage': ?storage,
  };
}

class ScannedReceipt {
  ScannedReceipt({required this.store, required this.date, required this.lines});
  String? store;
  DateTime? date;
  final List<ReceiptLine> lines;

  factory ScannedReceipt.fromJson(Map<String, dynamic> j) => ScannedReceipt(
    store: j['store_name'] as String?,
    date: DateTime.tryParse('${j['purchase_date']}'),
    lines: [for (final i in j['items'] as List) ReceiptLine.fromJson(i as Map<String, dynamic>)],
  );
}

/// Raised with a message the user can act on ("Retake the photo in better light").
/// The stages of reading a receipt, in order, as the server confirms each one.
enum ScanStep { sent, text, items }

class ReceiptError implements Exception {
  ReceiptError(this.message, {this.unreadable = false, this.offline = false, this.step = ScanStep.sent});
  final String message;
  final ScanStep step; // the stage that failed
  final bool unreadable; // the photo itself was the problem: offer a retake
  final bool offline; // the server couldn't be reached: keep the photo for later
  @override
  String toString() => message;
}

/// One thing heard by voice input, matched to a receipt line by the server.
class ExpiryChange {
  ExpiryChange({
    required this.heard,
    this.lineId,
    this.candidates = const [],
    this.date,
    this.storage,
    this.saidTwice = false,
  });
  final String heard;
  String? lineId; // null until matched or chosen
  final List<String> candidates; // line ids when the words fit several
  DateTime? date;
  final String? storage;
  final bool saidTwice;
  bool accepted = true;

  factory ExpiryChange.fromJson(Map<String, dynamic> j) => ExpiryChange(
    heard: j['heard'] as String? ?? '',
    lineId: j['item_id'] as String?,
    candidates: [for (final c in (j['candidates'] as List? ?? [])) c as String],
    date: j['date'] == null ? null : DateTime.tryParse(j['date'] as String),
    storage: j['storage'] as String?,
    saidTwice: j['said_twice'] == true,
  );
}


/// One line of a saved receipt, as confirmed on the review screen.
typedef SavedLine = ({String name, double qty, String unit, double unitPrice, double discount});

/// A receipt kept in Simpan: what was bought, exactly as the user confirmed it. Read-only.
class SavedReceipt {
  SavedReceipt({required this.id, required this.store, required this.date, required this.total, required this.lines});
  final String id;
  final String? store;
  final DateTime date;
  final double total;
  final List<SavedLine> lines;

  static double lineTotal(SavedLine l) => round2((l.qty * l.unitPrice - l.discount).clamp(0, double.infinity));

  /// From a receipts row with its frozen `lines`, or, for receipts saved before lines were kept,
  /// rebuilt from its items as they are now (the price per unit already has the discount in it).
  factory SavedReceipt.fromRow(Map<String, dynamic> r) {
    final frozen = r['lines'] as List?;
    final items = (r['inventory_items'] as List?) ?? const [];
    return SavedReceipt(
      id: r['id'] as String,
      store: r['store_name'] as String?,
      date: DateTime.parse(r['purchase_date'] as String),
      total: _n(r['total_amount']),
      lines: frozen != null
          ? [
              for (final l in frozen.cast<Map<String, dynamic>>())
                (
                  name: l['name'] as String,
                  qty: _n(l['quantity']),
                  unit: l['unit'] as String? ?? 'pcs',
                  unitPrice: _n(l['unit_price']),
                  discount: _n(l['discount']),
                ),
            ]
          : [
              for (final i in items.cast<Map<String, dynamic>>())
                (
                  name: i['name'] as String,
                  qty: _n(i['purchased_qty']),
                  unit: i['unit'] as String? ?? 'pcs',
                  unitPrice: _n(i['unit_price']),
                  discount: 0.0,
                ),
            ],
    );
  }
}
