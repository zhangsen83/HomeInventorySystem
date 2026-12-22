import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';

void main() {
  test('fromRow parses a view row', () {
    final i = PantryItem.fromRow({'id':'a','name':'Milk','category':'dairy','unit':'bottle','storage':'fridge',
      'quantity':'1.00','purchased_qty':1,'unit_price':'7.50','days_left':1,'expiry_source':'estimated',
      'receipt_id':null,'purchase_date':'2026-10-18','expiry_date':'2026-10-21'});
    expect(i.quantity, 1.0); expect(i.unitPrice, 7.5); expect(i.storage, Storage.fridge); expect(i.estimated, true);
    expect(i.purchasedQty, 1.0); expect(i.daysLeft, 1); expect(i.receiptId, isNull);
    expect(i.expiryDate, DateTime(2026, 10, 21));
  });
  test('labels and titles', () {
    expect(Storage.values.map((s) => s.label), ['Fridge', 'Freezer', 'Shelf']);
    expect(PantryGroup.values.map((g) => g.title), ['Expired', 'Use first', 'This week', 'Later']);
  });
}
