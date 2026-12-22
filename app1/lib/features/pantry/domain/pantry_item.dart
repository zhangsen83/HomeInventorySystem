enum Storage {
  fridge('Fridge'),
  freezer('Freezer'),
  shelves('Shelf');

  const Storage(this.label);
  final String label;
}

enum PantryGroup {
  expired('Expired'),
  useFirst('Use first'),
  thisWeek('This week'),
  later('Later');

  const PantryGroup(this.title);
  final String title;
}

double _num(Object? v) => v is num ? v.toDouble() : double.parse(v.toString());

class PantryItem {
  PantryItem({
    required this.id,
    required this.name,
    required this.category,
    required this.unit,
    required this.storage,
    required this.quantity,
    required this.purchasedQty,
    required this.unitPrice,
    required this.daysLeft,
    required this.estimated,
    required this.receiptId,
    required this.purchaseDate,
    required this.expiryDate,
  });

  final String id, name, category, unit;
  final Storage storage;
  final double quantity, purchasedQty, unitPrice;
  final int daysLeft;
  final bool estimated;
  final String? receiptId;
  final DateTime purchaseDate, expiryDate;

  PantryItem copyWith({double? quantity}) => PantryItem(
        id: id, name: name, category: category, unit: unit, storage: storage,
        quantity: quantity ?? this.quantity, purchasedQty: purchasedQty,
        unitPrice: unitPrice, daysLeft: daysLeft, estimated: estimated,
        receiptId: receiptId, purchaseDate: purchaseDate, expiryDate: expiryDate,
      );

  factory PantryItem.fromRow(Map<String, dynamic> row) => PantryItem(
        id: row['id'] as String,
        name: row['name'] as String,
        category: row['category'] as String,
        unit: row['unit'] as String,
        // 'boxes' only until 12_storage_three_places.sql has run.
        storage: row['storage'] == 'boxes'
            ? Storage.shelves
            : Storage.values.byName(row['storage'] as String),
        quantity: _num(row['quantity']),
        purchasedQty: _num(row['purchased_qty']),
        unitPrice: _num(row['unit_price']),
        daysLeft: _num(row['days_left']).toInt(),
        estimated: row['expiry_source'] == 'estimated',
        receiptId: row['receipt_id'] as String?,
        purchaseDate: DateTime.parse(row['purchase_date'] as String),
        expiryDate: DateTime.parse(row['expiry_date'] as String),
      );
}
