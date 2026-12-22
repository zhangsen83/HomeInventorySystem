import 'package:simpan/features/pantry/domain/pantry_item.dart';

PantryItem _i(String id, String name, String category, Storage storage,
        double qty, String unit, double price, int days, bool est) =>
    PantryItem(
      id: id, name: name, category: category, unit: unit, storage: storage,
      quantity: qty, purchasedQty: qty, unitPrice: price, daysLeft: days,
      estimated: est, receiptId: null,
      purchaseDate: DateTime(2026, 1, 1), expiryDate: DateTime(2026, 1, 3),
    );

List<PantryItem> seedItems() => [
      _i('milk', 'Milk', 'dairy', Storage.fridge, 1, 'bottle', 7.50, 1, false),
      _i('spinach', 'Spinach', 'vegetables', Storage.fridge, 1, 'bunch', 3, 2, true),
      _i('bananas', 'Bananas', 'fruits', Storage.shelves, 3, 'pc', 1, 3, false),
      _i('eggs', 'Eggs', 'eggs', Storage.fridge, 5, 'pc', 0.5, 5, true),
      _i('cheddar', 'Cheddar', 'dairy', Storage.fridge, 1, 'block', 12, 18, false),
      _i('yogurt', 'Yogurt', 'dairy', Storage.fridge, 1, 'cup', 4, -2, false),
    ];
