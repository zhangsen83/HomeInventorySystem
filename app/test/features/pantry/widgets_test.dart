import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';
import 'package:simpan/features/pantry/presentation/widgets/pantry_row.dart';
import 'package:simpan/core/widgets/widgets.dart';

PantryItem item({String name = 'Fresh Milk', int days = 1, bool est = false}) =>
    PantryItem(
      id: '1', name: name, category: 'dairy', unit: 'bottle',
      storage: Storage.fridge, quantity: 1, purchasedQty: 1, unitPrice: 7.5,
      daysLeft: days, estimated: est, receiptId: null,
      purchaseDate: DateTime(2026, 1, 1), expiryDate: DateTime(2026, 1, 3),
    );

Widget wrap(Widget w, {double width = 360}) => MaterialApp(
    home: Scaffold(body: Center(child: SizedBox(width: width, child: w))));

void main() {
  testWidgets('estimated pill reads ~2 days, amber', (t) async {
    await t.pumpWidget(wrap(const ExpiryPill(daysLeft: 2, estimated: true)));
    expect(find.text('~2 days'), findsOneWidget);
    expect(find.bySemanticsLabel('~2 days, estimated'), findsOneWidget);
  });

  testWidgets('tomorrow has no tilde even when estimated', (t) async {
    await t.pumpWidget(wrap(const ExpiryPill(daysLeft: 1, estimated: true)));
    expect(find.text('Tomorrow'), findsOneWidget);
  });

  testWidgets('expired pill', (t) async {
    await t.pumpWidget(wrap(const ExpiryPill(daysLeft: -1)));
    expect(find.text('Expired'), findsOneWidget);
  });

  testWidgets('row meta and tap', (t) async {
    var taps = 0;
    await t.pumpWidget(wrap(PantryRow(item: item(), onTap: () => taps++)));
    expect(find.text('Fridge · 1 bottle · RM 7.50'), findsOneWidget);
    await t.tap(find.text('Fresh Milk'));
    expect(taps, 1);
    expect(t.getSize(find.byType(PantryRow)).height, greaterThanOrEqualTo(64));
  });

  testWidgets('long name is ellipsised', (t) async {
    const name = 'Dutch Lady Pure Farm Full Cream Fresh Milk 1L';
    await t.pumpWidget(wrap(PantryRow(item: item(name: name))));
    final text = t.widget<Text>(find.text(name));
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(t.takeException(), isNull);
  });

  for (final scale in [1.0, 1.5]) {
    testWidgets('narrow 320px row, text scale $scale, nothing overflows', (t) async {
      const name = 'Dutch Lady Pure Farm Full Cream Fresh Milk 1L';
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
              body: SizedBox(
                  width: 320,
                  child: PantryRow(item: item(name: name, days: -12, est: true)))),
        ),
      ));
      expect(t.takeException(), isNull);
      expect(t.getRect(find.text('Expired 12 days ago')).right, lessThanOrEqualTo(320));
      expect(t.getSize(find.text(name)).width, greaterThan(40));
    });
  }
}
