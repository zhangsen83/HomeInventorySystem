import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';

import 'fake_pantry_repository.dart';

PantryItem _item(String id, double q) => PantryItem(
      id: id, name: id, category: 'c', unit: 'pcs', storage: Storage.fridge,
      quantity: q, purchasedQty: q, unitPrice: 1, daysLeft: 3, estimated: false,
      receiptId: null, purchaseDate: DateTime(2026, 1, 1),
      expiryDate: DateTime(2026, 1, 4),
    );

void main() {
  test('partial markUsed reduces, full removes', () async {
    final r = FakePantryRepository([_item('a', 3)]);
    await r.markUsed('a', 1);
    expect((await r.activeItems()).single.quantity, 2);
    await r.markUsed('a', 2);
    expect(await r.activeItems(), isEmpty);
    expect(r.calls, ['markUsed:a:1.0', 'markUsed:a:2.0']);
  });

  test('failNext throws once, still records call', () async {
    final r = FakePantryRepository([_item('a', 1)])..failNext = true;
    await expectLater(r.remove('a'), throwsException);
    await r.remove('a');
    expect(r.calls, ['remove:a', 'remove:a']);
    expect(await r.activeItems(), isEmpty);
  });
}
