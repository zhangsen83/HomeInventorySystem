import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/core/theme/theme.dart';
import 'package:simpan/features/receipts/domain/receipt.dart';
import 'package:simpan/features/receipts/presentation/receipts_screen.dart';

import '../../fakes/fake_receipt_repository.dart';

Future<void> pumpReceipts(WidgetTester t, FakeReceiptRepository repo) async {
  t.view.physicalSize = const Size(800, 2000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: ReceiptsScreen(repo: repo, today: DateTime(2026, 12, 19)),
  ));
  await t.pumpAndSettle();
}

final _lotus = SavedReceipt.fromRow({
  'id': 'r1', 'store_name': "Lotus's", 'purchase_date': '2026-12-15', 'total_amount': 16.60,
  'lines': [
    {'name': 'Chicken thigh', 'quantity': 1, 'unit': 'pack', 'unit_price': 12.90, 'discount': 0},
    {'name': 'Gardenia bread', 'quantity': 1, 'unit': 'loaf', 'unit_price': 4.20, 'discount': 0.5},
  ],
  // Edited later in the pantry: a frozen receipt must not follow.
  'inventory_items': [
    {'name': 'Chicken (renamed)', 'purchased_qty': 1, 'unit': 'pack', 'unit_price': 12.90},
  ],
});

void main() {
  test('a receipt keeps the lines as confirmed, even after items are edited', () {
    expect(_lotus.lines.map((l) => l.name), ['Chicken thigh', 'Gardenia bread']);
    expect(SavedReceipt.lineTotal(_lotus.lines[1]), 3.70); // 4.20 less 0.50
  });

  test('a receipt saved before lines were kept is rebuilt from its items', () {
    final old = SavedReceipt.fromRow({
      'id': 'r0', 'store_name': 'AEON', 'purchase_date': '2026-11-02', 'total_amount': 18.90,
      'lines': null,
      'inventory_items': [
        {'name': 'Rice 5kg', 'purchased_qty': 1, 'unit': 'bag', 'unit_price': 18.90},
      ],
    });
    expect(old.lines.single, (name: 'Rice 5kg', qty: 1.0, unit: 'bag', unitPrice: 18.90, discount: 0.0));
  });

  testWidgets('receipts are listed by month with this month\u2019s total', (t) async {
    final repo = FakeReceiptRepository()
      ..receipts = [
        _lotus,
        SavedReceipt(id: 'r0', store: 'AEON', date: DateTime(2026, 11, 2), total: 18.90, lines: const []),
      ];
    await pumpReceipts(t, repo);
    expect(find.text('RM 16.60 this month · 1 receipt'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text("Lotus's"), findsOneWidget);
    expect(find.text('15 Dec · 2 items'), findsOneWidget);
  });

  testWidgets('a receipt opens like the paper one and cannot be edited', (t) async {
    await pumpReceipts(t, FakeReceiptRepository()..receipts = [_lotus]);
    await t.tap(find.text("Lotus's"));
    await t.pumpAndSettle();
    expect(find.text('15 Dec 2026 · saved in Simpan'), findsOneWidget);
    expect(find.text('Chicken thigh'), findsOneWidget);
    expect(find.text('1 loaf × 4.20 · less 0.50'), findsOneWidget);
    expect(find.text('3.70'), findsOneWidget);
    expect(find.text('RM 16.60'), findsOneWidget);
    expect(find.byType(TextField), findsNothing); // read-only
  });

  testWidgets('no receipts yet says where they come from', (t) async {
    await pumpReceipts(t, FakeReceiptRepository());
    expect(find.text('No receipts yet. Scan one and it will be kept here.'), findsOneWidget);
  });
}
